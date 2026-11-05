#!/bin/sh
# Patch the existing provider without requiring account-wide DescribeDomains permission.
set -eu
ROOT_DIR=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
TARGET_DIR=${1:?Usage: prepare-alidns.sh destination}
MODULE=github.com/libdns/alidns
VERSION=v1.0.7

go mod download "$MODULE@$VERSION"
mkdir -p "$TARGET_DIR"
cp -R "$(go env GOMODCACHE)/$MODULE@$VERSION/." "$TARGET_DIR/"
chmod -R u+w "$TARGET_DIR"
cd "$TARGET_DIR"
git apply --check "$ROOT_DIR/patches/alidns-scoped-domain-info.patch"
git apply "$ROOT_DIR/patches/alidns-scoped-domain-info.patch"
gofmt -w client_actions.go models.go scoped_domain_test.go
# Upstream's other tests call real DNS APIs. These regression tests use an in-memory transport.
go test -count=1 -run '^TestScopedDomainInfo$' ./...
