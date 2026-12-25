#!/bin/bash
# macOS, Xcode 26+ and backend npm ci. Isolated, synthetic network test.
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
swiftc -swift-version 6 -parse-as-library -emit-library -emit-module -module-name LanguifyKit \
  -emit-module-path "$scratch/LanguifyKit.swiftmodule" -o "$scratch/libLanguifyKit.dylib" \
  Packages/LanguifyKit/Sources/LanguifyKit/*/*.swift
swiftc -swift-version 6 -parse-as-library -D DEBUG -I "$scratch" -L "$scratch" -lLanguifyKit \
  App/Sources/Features/Conversations/PilotLink.swift scripts/conversations/Loopback.swift -o "$scratch/check"
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj /CN=127.0.0.1 \
  -addext extendedKeyUsage=serverAuth -addext subjectAltName=IP:127.0.0.1 -keyout "$scratch/key" -out "$scratch/cert" 2>/dev/null
cd backend
node --import tsx --input-type=module - "$scratch" <<'JS'
import { createHash, randomBytes, X509Certificate } from "node:crypto";
import { spawn } from "node:child_process";
import { once } from "node:events";
import { readFileSync } from "node:fs";
import { Ledger } from "./scripts/pilot/ledger.ts";
import { buildPilot } from "./scripts/pilot/server.ts";
const dir = process.argv[2];
const cert = readFileSync(dir + "/cert");
const tokens = [randomBytes(32).toString("hex"), randomBytes(32).toString("hex")];
const digests = tokens.map(token => createHash("sha256").update(token).digest("hex"));
const relay = await buildPilot(Ledger.create(":memory:", ...digests), {cert, key: readFileSync(dir + "/key")});
try {
  const port = new URL(await relay.app.listen({host:"127.0.0.1", port:0})).port;
  const clients = spawn(dir + "/check", [], {stdio:["pipe","inherit","inherit"], timeout:30000});
  clients.stdin.end([port, new X509Certificate(cert).raw.toString("base64"), ...tokens].join("\n")+"\n");
  const [code] = await once(clients, "exit");
  process.exitCode = code ?? 1;
} finally {
  relay.disable();
  await relay.app.close();
}
JS
