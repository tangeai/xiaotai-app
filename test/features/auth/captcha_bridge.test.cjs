// Run with node --test test/features/auth/captcha_bridge.test.cjs.
// Execute the actual WebView script without loading the remote SDK.
const test = require('node:test');
const assert = require('node:assert/strict');
const vm = require('node:vm');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');

const source = readFileSync(join(__dirname, '../../../lib/features/auth/captcha_gateway.dart'), 'utf8');
const script = source.split('<script>')[1].split('</script>')[0].replace('__WEB_ID__', '"web"');

function start(verify, load = true) {
  const messages = [];
  const state = { messages, verified: 0, destroyed: 0 };
  const context = {
    innerWidth: 320,
    document: {
      createElement: () => ({}),
      head: { appendChild: tag => { state.tag = tag; } },
    },
    CaptchaBridge: { postMessage: data => messages.push(JSON.parse(data)) },
    initNECaptcha(options, ready, fail) {
      Object.assign(state, { options, ready, fail });
      ready({
        destroy() { state.destroyed++; },
        verify() { state.verified++; verify?.(options); },
      });
    },
  };
  context.window = context;
  vm.runInNewContext(script, context);
  state.dispose = context.disposeCaptcha;
  if (load) state.tag.onload();
  return state;
}

test('silent success requires no DOM or refresh and completes once', async () => {
  const s = start(o => o.onVerify(null, { validate: 'ticket' }));
  assert.equal(s.options.mode, 'popup');
  assert.equal(s.options.apiVersion, 2);
  assert.equal(s.options.captchaId, 'web');
  assert.equal(s.verified, 1);
  s.options.onClose();
  s.options.onVerify(null, { validate: 'extra' });
  await Promise.resolve();
  assert.equal(s.destroyed, 1);
  assert.deepEqual(s.messages, [{ type: 'ready' }, { type: 'success', validate: 'ticket' }]);
});

test('interactive or delayed success waits for SDK callback', () => {
  const s = start();
  assert.deepEqual(s.messages, [{ type: 'ready' }]);
  s.options.onVerify(null, { validate: 'delayed' });
  assert.deepEqual(s.messages[1], { type: 'success', validate: 'delayed' });
});

test('failed, invalid and cancelled attempts reject late success', () => {
  for (const [action, type] of [
    [o => o.onVerify(true, { validate: 'bad' }), 'error'],
    [o => o.onVerify(null, { validate: ' ' }), 'error'],
    [o => o.onClose(), 'close'],
    [() => { throw Error(); }, 'error'],
  ]) {
    const s = start(action);
    s.options.onVerify(null, { validate: 'late' });
    assert.deepEqual(s.messages, [{ type: 'ready' }, { type }]);
  }
  const s = start(null, false);
  s.tag.onerror();
  s.tag.onload();
  assert.deepEqual(s.messages, [{ type: 'error' }]);
});

test('timeout or teardown disposes the old instance before retry', async () => {
  const old = start();
  old.dispose();
  old.dispose();
  const retry = start();
  old.options.onVerify(null, { validate: 'late' });
  retry.options.onVerify(null, { validate: 'fresh' });
  await Promise.resolve();
  assert.equal(old.destroyed, 1);
  assert.deepEqual(old.messages, [{ type: 'ready' }]);
  assert.equal(retry.messages[1].validate, 'fresh');
});
