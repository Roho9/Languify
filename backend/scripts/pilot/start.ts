import { readFileSync } from "node:fs";
import { isIPv4 } from "node:net";
import { isAbsolute } from "node:path";
import { Ledger } from "./ledger.js";
import { buildPilot } from "./server.js";

process.umask(0o077);

async function run() {
  const env = process.env;
  const path = env.PILOT_ROSTER;
  if (env.NODE_ENV !== "development" || !path || !isAbsolute(path)) throw Error();
  if (process.argv[2] === "init") {
    Ledger.create(path, env.PILOT_A_SHA256 ?? "", env.PILOT_B_SHA256 ?? "").close();
    return;
  }
  if (process.argv[2] === "purge") {
    Ledger.open(path).close();
    return;
  }
  const host = env.PILOT_HOST ?? "127.0.0.1";
  if (env.PILOT_ENABLED !== "two-verified-adults" || !isIPv4(host) ||
      !/^(127\.|10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)/.test(host)) throw Error();

  const { app, disable } = await buildPilot(Ledger.open(path), {
    cert: readFileSync(env.PILOT_CERT ?? ""), key: readFileSync(env.PILOT_KEY ?? ""),
  });
  function stop() { disable(); void app.close(); }
  process.once("SIGINT", stop);
  process.once("SIGTERM", stop);
  setTimeout(stop, 3_600_000).unref();
  await app.listen({ host, port: 8790 });
}
run().catch(() => {
  process.stderr.write("Private pilot unavailable. Check setup and safety ledger.\n");
  process.exitCode = 1;
});
