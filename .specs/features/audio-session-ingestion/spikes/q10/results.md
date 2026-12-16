# Spike Q10 results: SeaweedFS on kind

**Run:** 2026-12-15, cluster `kind-atdm-dev` (Kubernetes v1.37.0, Docker Desktop), namespace
`atdm-spike-s3` (deleted at the end)
**Image:** `chrislusf/seaweedfs:4.58` —
`sha256:f26673b1a6c7545d8b68f70513ebe07b71d2c5d1173357039e5b679bcb5ea168`
(`weed version` → `30GB 4.58 de24ffb09 linux amd64`)
**Client:** Python 3.12.10, boto3 1.45.0, SigV4, path-style, `us-east-1`
**Command:** `.\run.ps1 -Python <venv with boto3 and requests>`
**Verdict:** C1–C10 pass. Q10 is closed: SeaweedFS is fit for development and tests.

## Checks

| # | Result | Evidence |
| --- | --- | --- |
| C1 | PASS | `create_bucket` → 200 for `raw-audio`, `transcripts`, `other` |
| C2 | PASS | presigned PUT (60 s) of 1 MiB → 200; object exists |
| C3 | PASS | the `A/u1` URL used for `A/u2` → 403; `A/u2` not created |
| C4 | PASS | PUT 15 s after a 10 s URL → 403; object not created |
| C5 | PASS | HEAD → `ContentLength` 1 048 576 |
| C6 | PASS | GET → SHA-256 equal to the uploaded bytes |
| C7 | PASS | DELETE 204, DELETE again 204, HEAD 404 |
| C8 | PASS | `LastModified` returned per object (second precision); client filter kept only `A/old` |
| C9 | PASS | outsider HEAD/GET on `raw-audio` → 403; `spike-api` GET on `transcripts` → 403; presigned PUT signed by the outsider → 403 |
| C10 | PASS | presigned PUT of 2 GiB → 200 in 45.3 s; HEAD size 2 147 483 648; GET in 22.0 s; SHA-256 match |
| C11 | INFO | `Content-Length` signed into the URL; 1 MiB with a 1 MiB URL → 200; **2 MiB with a 1 MiB URL → 403** |

Raw output per check: [contract-results.json](contract-results.json).

## Footprint

| Measure | Value |
| --- | --- |
| memory, peak during C10 (working set) | 770 MiB |
| memory, at rest after the run | 746 MB |
| CPU at rest | about 1 % |
| disk under `/data` after C10 | 2.0 GB (one 2 GiB object, no visible overhead) |

The working set stays near 750 MiB after the upload, against a 1 GiB limit. For the
development manifest in S1, the limit should be 1.5 GiB to leave headroom for two
concurrent uploads.

## What this changes in the plan

- The `SeaweedFS S3 gateway` row of `## External behavior` becomes `sandbox`, dated
  2026-12-15, pointing here.
- C11 shows the store enforces a signed `Content-Length`. `POST /api/v1/audio-uploads`
  can sign the declared `size_bytes` into the URL, so an oversized upload is refused at
  the store and never fills the disk; criterion 8 stays as a second check. C11 joins the
  criterion 52 contract suite, so Amazon S3 has to show the same in Q12.

## Not covered

- Behavior under concurrent uploads, and restarts of the pod during an upload.
- Persistence: the spike used `emptyDir`. S1 uses a PVC.
- Amazon S3 in the production AWS account: that is Q12, the last step of the build order.
