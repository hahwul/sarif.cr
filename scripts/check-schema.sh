#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

curl -fsSL --retry 3 "https://raw.githubusercontent.com/oasis-tcs/sarif-spec/1742a253eb654bf8a4ed7c60eaef7412b2c23553/sarif-2.1/schema/sarif-schema-2.1.0.json" -o "$tmp/schema.json"
crystal run examples/build.cr -- --json > "$tmp/output.json"
check-jsonschema --schemafile "$tmp/schema.json" "$tmp/output.json"
