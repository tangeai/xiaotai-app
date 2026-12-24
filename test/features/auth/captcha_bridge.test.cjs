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
    MutationObserver: class {
      constructor(inspect) { state.inspect = inspect; }
      observe() {}
      disconnect() { state.disconnected = true; }
    },
    getComputedStyle: node => ({ opacity: '1', ...node.style }),
    addEventListener() {},
    removeEventListener() {},
    document: {
      addEventListener() {},
      removeEventListener() {},
      querySelectorAll: () => state.panel ? [state.panel] : [],
      elementFromPoint: () => state.hit,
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

function node() {
  return {
    getAttribute: () => null,
    getBoundingClientRect: () => ({ left: 0, top: 0, width: 200, height: 100 }),
    contains(hit) { return hit === this; },
  };
}

test('ready, empty popup, spinner and slow silent verification never open UI', () => {
  const s = start();
  s.panel = { ...node(), querySelector: () => null, querySelectorAll: () => [] };
  s.options.onShow();
  s.options.onReady();
  s.panel.querySelectorAll = () => [node()];
  s.inspect();
  s.options.onVerify(null, { validate: 'silent' });
  s.inspect();
  assert.equal(s.disconnected, true);
  assert.deepEqual(s.messages.map(m => m.type), ['ready', 'success']);
});

for (const kind of ['slider', 'click']) {
  test(kind + ' waits for loaded, unobscured content and only opens once', () => {
    const s = start();
    const image = { ...node(), complete: false, naturalWidth: 200 };
    const slider = kind === 'slider' ? node() : null;
    const spinner = node();
    s.panel = {
      ...node(),
      querySelectorAll: () => [spinner],
      querySelector: selector => ({ '.yidun_bg-img': image, '.yidun_slider': slider })[selector],
    };
    s.hit = slider || image;
    s.inspect();
    spinner.style = { display: 'none' };
    s.inspect();
    image.complete = true;
    s.panel.style = { opacity: '0' };
    s.inspect();
    s.panel.style = {};
    s.hit = spinner;
    s.inspect();
    assert.deepEqual(s.messages, [{ type: 'ready' }]);
    s.hit = slider || image;
    s.inspect();
    s.options.onShow();
    s.options.onClose();
    s.options.onVerify(null, { validate: 'late' });
    assert.deepEqual(s.messages.map(m => m.type), ['ready', 'challenge', 'close']);
  });
}
