#!/usr/bin/env sh
set -eu

kubectl config use-context kind-atdm-dev >/dev/null
kubectl get pods -n atdm

curl --fail --silent http://127.0.0.1:30080/api/v1/status
