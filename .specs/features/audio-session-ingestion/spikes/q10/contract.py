"""Spike Q10: S3 contract checks C1-C11 against an S3-compatible endpoint.

Reads the endpoint and the four identities from the environment (set by run.ps1).
Prints one line per check: PASS/FAIL/INFO and the evidence. Exit code 1 if any of
C1-C10 fails. Test data is random bytes; nothing real is uploaded.
"""

import hashlib
import json
import os
import subprocess
import sys
import tempfile
import threading
import time
from datetime import datetime, timezone

import boto3
import requests
from botocore.config import Config
from botocore.exceptions import ClientError

ENDPOINT = os.environ["S3_ENDPOINT"]
MiB = 1024 * 1024
GiB = 1024 * MiB
BIG = int(os.environ.get("SPIKE_BIG_BYTES", str(2 * GiB)))
NODE = os.environ.get("SPIKE_KIND_NODE", "atdm-dev-control-plane")

results = []


def client(identity):
    prefix = identity.upper().replace("-", "_")
    return boto3.client(
        "s3",
        endpoint_url=ENDPOINT,
        aws_access_key_id=os.environ[f"{prefix}_ACCESS_KEY"],
        aws_secret_access_key=os.environ[f"{prefix}_SECRET_KEY"],
        region_name="us-east-1",
        config=Config(signature_version="s3v4", s3={"addressing_style": "path"}, retries={"max_attempts": 1}),
    )


admin, api, worker, outsider = (client(n) for n in ("spike-admin", "spike-api", "spike-worker", "spike-outsider"))


def record(check, ok, evidence, gate=True):
    status = ("PASS" if ok else "FAIL") if gate else "INFO"
    results.append({"check": check, "status": status, "evidence": evidence})
    print(f"{check} {status} {evidence}", flush=True)


def status_of(fn):
    try:
        fn()
        return 200
    except ClientError as e:
        return int(e.response["ResponseMetadata"]["HTTPStatusCode"])


def presign_put(c, key, ttl, **extra):
    params = {"Bucket": "raw-audio", "Key": key, **extra}
    return c.generate_presigned_url("put_object", Params=params, ExpiresIn=ttl)


def exists(c, bucket, key):
    return status_of(lambda: c.head_object(Bucket=bucket, Key=key)) == 200


def run(check, fn):
    try:
        fn()
    except Exception as e:  # a crash inside a check is a failure of that check, not of the run
        record(check, False, f"exception: {type(e).__name__}: {e}")


def c1():
    codes = {b: status_of(lambda b=b: admin.create_bucket(Bucket=b)) for b in ("raw-audio", "transcripts", "other")}
    record("C1", all(v == 200 for v in codes.values()), f"create_bucket {codes}")


DATA_1M = os.urandom(MiB)


def c2():
    url = presign_put(api, "A/u1", 60)
    r = requests.put(url, data=DATA_1M, timeout=60)
    record("C2", r.status_code == 200 and exists(worker, "raw-audio", "A/u1"), f"PUT {r.status_code}, object exists={exists(worker, 'raw-audio', 'A/u1')}")
    return url


def c3(url_u1):
    url_u2 = url_u1.replace("/A/u1?", "/A/u2?")
    r = requests.put(url_u2, data=b"x" * 1024, timeout=60)
    present = exists(worker, "raw-audio", "A/u2")
    record("C3", r.status_code == 403 and not present, f"PUT with u1 URL on u2 -> {r.status_code}, u2 exists={present}")


def c4():
    url = presign_put(api, "A/expired", 10)
    time.sleep(15)
    r = requests.put(url, data=b"x" * 1024, timeout=60)
    present = exists(worker, "raw-audio", "A/expired")
    record("C4", r.status_code == 403 and not present, f"PUT 15 s after a 10 s URL -> {r.status_code}, object exists={present}")


def c5():
    h = worker.head_object(Bucket="raw-audio", Key="A/u1")
    record("C5", h["ContentLength"] == MiB, f"HEAD ContentLength={h['ContentLength']}")


def c6():
    body = worker.get_object(Bucket="raw-audio", Key="A/u1")["Body"].read()
    ok = hashlib.sha256(body).hexdigest() == hashlib.sha256(DATA_1M).hexdigest()
    record("C6", ok, f"GET sha256 match={ok}")


def c7():
    d1 = worker.delete_object(Bucket="raw-audio", Key="A/u1")["ResponseMetadata"]["HTTPStatusCode"]
    d2 = worker.delete_object(Bucket="raw-audio", Key="A/u1")["ResponseMetadata"]["HTTPStatusCode"]
    h = status_of(lambda: worker.head_object(Bucket="raw-audio", Key="A/u1"))
    record("C7", d1 == 204 and d2 == 204 and h == 404, f"DELETE {d1}, DELETE again {d2}, HEAD {h}")


def c8():
    worker.put_object(Bucket="raw-audio", Key="A/old", Body=b"old")
    time.sleep(3)
    cutoff = datetime.now(timezone.utc)
    time.sleep(3)
    worker.put_object(Bucket="raw-audio", Key="A/new", Body=b"new")
    listed = worker.list_objects_v2(Bucket="raw-audio", Prefix="A/").get("Contents", [])
    stamps = {o["Key"]: o["LastModified"].isoformat() for o in listed}
    older = sorted(o["Key"] for o in listed if o["LastModified"] < cutoff)
    record("C8", older == ["A/old"] and "A/new" in stamps, f"listed {stamps}; older than cutoff {older}")


def c9():
    worker.put_object(Bucket="transcripts", Key="s1/g1.json", Body=b"{}")
    codes = {
        "outsider HEAD raw-audio/A/new": status_of(lambda: outsider.head_object(Bucket="raw-audio", Key="A/new")),
        "outsider GET raw-audio/A/new": status_of(lambda: outsider.get_object(Bucket="raw-audio", Key="A/new")),
        "api GET transcripts/s1/g1.json": status_of(lambda: api.get_object(Bucket="transcripts", Key="s1/g1.json")),
        "outsider PUT presigned raw-audio": requests.put(presign_put(outsider, "A/outsider", 60), data=b"x", timeout=60).status_code,
    }
    record("C9", all(v == 403 for v in codes.values()), f"{codes}")


def sample_stats(stop, peak):
    while not stop.is_set():
        try:
            out = subprocess.run(
                ["docker", "exec", NODE, "crictl", "stats", "--label", "io.kubernetes.pod.namespace=atdm-spike-s3", "-o", "json"],
                capture_output=True, text=True, timeout=10,
            ).stdout
            for s in json.loads(out).get("stats", []):
                mem = int(s.get("memory", {}).get("workingSetBytes", {}).get("value", 0))
                peak["mem"] = max(peak["mem"], mem)
        except Exception:
            pass
        stop.wait(2)


def c10():
    path = os.path.join(tempfile.gettempdir(), "q10-big.bin")
    h = hashlib.sha256()
    with open(path, "wb") as f:
        left = BIG
        while left:
            chunk = os.urandom(min(8 * MiB, left))
            h.update(chunk)
            f.write(chunk)
            left -= len(chunk)
    stop, peak = threading.Event(), {"mem": 0}
    t = threading.Thread(target=sample_stats, args=(stop, peak), daemon=True)
    t.start()
    try:
        url = presign_put(api, "A/big", 3600)
        t0 = time.time()
        with open(path, "rb") as f:
            r = requests.put(url, data=f, headers={"Content-Length": str(BIG)}, timeout=3600)
        up = time.time() - t0
        size = worker.head_object(Bucket="raw-audio", Key="A/big")["ContentLength"] if r.status_code == 200 else None
        t0 = time.time()
        g = hashlib.sha256()
        if size:
            for part in worker.get_object(Bucket="raw-audio", Key="A/big")["Body"].iter_chunks(8 * MiB):
                g.update(part)
        down = time.time() - t0
        ok = r.status_code == 200 and size == BIG and g.hexdigest() == h.hexdigest()
        record("C10", ok, f"PUT {r.status_code} in {up:.1f}s, size={size}, GET {down:.1f}s, sha256 match={g.hexdigest() == h.hexdigest()}, peak working set={peak['mem'] // MiB} MiB")
    finally:
        stop.set()
        os.remove(path)


def c11():
    exact = presign_put(api, "A/sized-exact", 60, ContentLength=MiB)
    r_exact = requests.put(exact, data=DATA_1M, timeout=60)
    bigger = presign_put(api, "A/sized-bigger", 60, ContentLength=MiB)
    r_bigger = requests.put(bigger, data=os.urandom(2 * MiB), timeout=60)
    signed = "content-length" in bigger.lower()
    record("C11", True, f"Content-Length in signed URL={signed}; 1 MiB with 1 MiB URL -> {r_exact.status_code}; 2 MiB with 1 MiB URL -> {r_bigger.status_code}", gate=False)


run("C1", c1)
u1 = None
try:
    u1 = c2()
except Exception as e:
    record("C2", False, f"exception: {type(e).__name__}: {e}")
if u1:
    run("C3", lambda: c3(u1))
for name, fn in (("C4", c4), ("C5", c5), ("C6", c6), ("C7", c7), ("C8", c8), ("C9", c9), ("C10", c10), ("C11", c11)):
    run(name, fn)

with open(os.environ.get("SPIKE_RESULTS_JSON", "contract-results.json"), "w", encoding="utf-8") as f:
    json.dump(results, f, indent=2)

failed = [r["check"] for r in results if r["status"] == "FAIL"]
print("FAILED: " + ", ".join(failed) if failed else "ALL GATED CHECKS PASSED", flush=True)
sys.exit(1 if failed else 0)
