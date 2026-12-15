// From this directory, against the installed Pi:
// pi=$(readlink -f "$(command -v pi)")
// PI_ROOT="${pi%/bin/pi}/lib/node_modules/pi-monorepo" nix-shell -p nodejs --run 'node --test test.mjs'
import assert from "node:assert/strict";
import test from "node:test";

const root = process.env.PI_ROOT;
assert.ok(root, "PI_ROOT must point to the built pi-monorepo package");
const { isRetryableAssistantError } = await import(`${root}/node_modules/@earendil-works/pi-ai/dist/utils/retry.js`);
const retryable = (errorMessage, stopReason = "error") => isRetryableAssistantError({ stopReason, errorMessage });

test("retry basispoints protocol errors only when the gateway confirms no tool ran", () => {
  const rejected = "basispoints_protocol_error: basispoints tool transport correction changed an operation; no tool was executed";
  assert.equal(retryable(rejected), true);
  assert.equal(retryable(rejected, "aborted"), false);
  assert.equal(retryable(rejected, "stop"), false);
  assert.equal(retryable("basispoints_protocol_error: invalid operation"), false);
  assert.equal(retryable("another_protocol_error: no tool was executed"), false);
  assert.equal(retryable("basispoints_protocol_error: invalid operation\nno tool was executed"), false);
});

test("retry 429 prompt throttling but not quota exhaustion", () => {
  assert.equal(retryable('jw2-openai API error (429): {"code":"prompt_repetition_policy"}'), true);
  assert.equal(retryable('jw2-openai API error (429): {"code":"insufficient_quota"}'), false);
});
