(() => {
  'use strict';
  const form = document.getElementById('join');
  const key = document.getElementById('key');
  const status = document.getElementById('status');
  const game = document.getElementById('game');
  const disconnect = document.getElementById('disconnect');
  const source = location.pathname === '/moonlight' ? 'moonlight' : 'steam';
  if (source === 'moonlight') {
    document.title = 'Pleazyng · Moonlight';
    document.querySelector('h1').textContent = 'Moonlight';
  }
  const code = location.hash.slice(1);
  if (/^[a-f\d]{64}$/i.test(code)) {
    key.value = code;
    history.replaceState(null, '', location.pathname);
  }

  let current = null;
  const send = (session, object) => {
    if (session.socket && session.socket.readyState === WebSocket.OPEN) {
      session.socket.send(JSON.stringify(object));
    }
  };
  function release(session) {
    for (const usage of session.keys) send(session, { type: 'key', usage, down: false });
    session.keys.clear();
    send(session, { type: 'pad', axes: [0, 0, 0, 0, 0, 0], mask: 0 });
    session.pad = '';
  }
  function end(session, message) {
    if (current !== session) return;
    current = null;
    session.secret = '';
    release(session);
    send(session, { type: 'end' });
    if (session.socket) session.socket.close();
    if (session.peer) session.peer.close();
    clearInterval(session.timer);
    clearTimeout(session.startup);
    if (game.cancelVideoFrameCallback && session.frame) game.cancelVideoFrameCallback(session.frame);
    game.srcObject = null;
    game.hidden = true;
    disconnect.hidden = true;
    form.hidden = false;
    status.textContent = message;
    key.focus();
  }
  function display(session) {
    if (current !== session) return;
    const now = performance.now();
    if (!session.playing) {
      session.playing = true;
      session.secret = '';
      status.textContent = '';
      clearTimeout(session.startup);
      game.focus();
    }
    if (now - session.lastDisplay > 150) {
      session.lastDisplay = now;
      send(session, { type: 'presented' });
    }
  }
  function watch(session) {
    if (game.requestVideoFrameCallback) {
      const next = () => {
        if (current !== session) return;
        display(session);
        session.frame = game.requestVideoFrameCallback(next);
      };
      session.frame = game.requestVideoFrameCallback(next);
    }
  }
  game.addEventListener('timeupdate', () => {
    if (current && !game.requestVideoFrameCallback && game.currentTime > 0) display(current);
  });
  const standard = [0, 1, 2, 3, 9, 10, -1, -1, 4, 6, 7, 8, 11, 12, 13, 14, 5];
  const axis = (value, low) => Number.isFinite(value) ? Math.round(Math.max(low, Math.min(1, value)) * 32767) : 0;

  async function handshakeProtocol(secret) {
    const issued = Math.floor(Date.now() / 1000).toString();
    const nonceBytes = crypto.getRandomValues(new Uint8Array(16));
    const nonce = Array.from(nonceBytes, value => value.toString(16).padStart(2, '0')).join('');
    const rawKey = new Uint8Array(secret.match(/../g).map(value => parseInt(value, 16)));
    const keyHandle = await crypto.subtle.importKey('raw', rawKey, { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
    const message = new TextEncoder().encode(`pleazyng-player-v1\n${issued}\n${nonce}`);
    const signature = new Uint8Array(await crypto.subtle.sign('HMAC', keyHandle, message));
    const proof = Array.from(signature, value => value.toString(16).padStart(2, '0')).join('');
    return `pleazyng.v1.${issued}.${nonce}.${proof}`;
  }

  function controller(session) {
    if (!session.playing || document.hidden || (session.companion ? !document.hasFocus() : document.activeElement !== game)) return;
    const pads = navigator.getGamepads ? Array.from(navigator.getGamepads()) : [];
    const pad = pads.find(value => value && value.connected && value.mapping === 'standard');
    let axes = [0, 0, 0, 0, 0, 0], mask = 0;
    if (pad) {
      axes = [axis(pad.axes[0], -1), axis(pad.axes[1], -1), axis(pad.axes[2], -1), axis(pad.axes[3], -1),
        axis(pad.buttons[6] && pad.buttons[6].value, 0), axis(pad.buttons[7] && pad.buttons[7].value, 0)];
      standard.forEach((bit, i) => {
        if (bit >= 0 && pad.buttons[i] && pad.buttons[i].pressed) mask |= 1 << bit;
      });
    }
    const packet = JSON.stringify({ type: 'pad', axes, mask });
    if (packet !== session.pad && session.socket && session.socket.readyState === WebSocket.OPEN &&
        session.socket.bufferedAmount < 8192) {
      session.socket.send(packet);
      session.pad = packet;
    }
  }

  function gather(peer) {
    if (peer.iceGatheringState === 'complete') return Promise.resolve();
    return new Promise((resolve, reject) => {
      const timeout = setTimeout(() => {
        peer.removeEventListener('icegatheringstatechange', change);
        reject(new Error('Network candidate gathering timed out'));
      }, 8000);
      function change() {
        if (peer.iceGatheringState === 'complete') {
          clearTimeout(timeout);
          peer.removeEventListener('icegatheringstatechange', change);
          resolve();
        }
      }
      peer.addEventListener('icegatheringstatechange', change);
    });
  }

  form.addEventListener('submit', async event => {
    event.preventDefault();
    if (current || !/^[a-f\d]{64}$/i.test(key.value)) return;
    const companion = event.submitter && event.submitter.value === 'controller';
    if (!companion && typeof RTCPeerConnection !== 'function') {
      status.textContent = 'This player needs WebRTC video support.';
      return;
    }
    const secret = key.value;
    key.value = '';
    if (companion) await controlRoku(secret);
    else await play(secret, false);
  });

  async function controlRoku(secret) {
    const session = { keys: new Set(), companion: true, playing: false, pad: '' };
    current = session;
    form.hidden = true;
    disconnect.hidden = false;
    status.textContent = 'Connecting to the Roku session…';
    session.startup = setTimeout(() => end(session, 'The Roku session did not answer.'), 10000);
    let socket;
    try {
      const protocol = await handshakeProtocol(secret);
      secret = '';
      if (current !== session) return;
      socket = new WebSocket('wss://' + location.host + '/play', protocol);
    } catch (_) {
      end(session, 'Could not authenticate with the game gateway.');
      return;
    }
    session.socket = socket;
    socket.onopen = () => {
      send(session, { type: 'roku-controller' });
    };
    socket.onmessage = event => {
      if (current !== session) return;
      try {
        const message = JSON.parse(event.data);
        if (message.type === 'error') end(session, message.message);
        if (message.type === 'controller-ready') {
          clearTimeout(session.startup);
          session.playing = true;
          status.textContent = 'Connected. Press a button on your gamepad to begin.';
          let ticks = 0;
          session.timer = setInterval(() => {
            controller(session);
            if (++ticks === 240) {
              ticks = 0;
              send(session, { type: 'ping' });
            }
          }, 33);
        }
      } catch (_) {
        end(session, 'Could not connect the gamepad.');
      }
    };
    socket.onclose = () => end(session, 'Disconnected.');
  }

  async function play(secret, compatible) {
    const session = { keys: new Set(), lastDisplay: -1000, pad: '', playing: false, secret };
    current = session;
    form.hidden = true;
    disconnect.hidden = false;
    status.textContent = 'Connecting…';
    session.startup = setTimeout(() => end(session, 'No video arrived from the game host.'), 90000);
    try {
      const peer = new RTCPeerConnection();
      session.peer = peer;
      peer.addTransceiver('video', { direction: 'recvonly' });
      peer.addTransceiver('audio', { direction: 'recvonly' });
      peer.ontrack = event => {
        if (current !== session) return;
        if (!game.srcObject) game.srcObject = new MediaStream();
        game.srcObject.addTrack(event.track);
        game.hidden = false;
        game.play().catch(() => { status.textContent = 'Select the video to play.'; });
      };
      peer.onconnectionstatechange = () => {
        if (peer.connectionState === 'failed') end(session, 'The media connection failed.');
      };
      await peer.setLocalDescription(await peer.createOffer());
      await gather(peer);
      if (current !== session) return;
      const protocol = await handshakeProtocol(session.secret);
      if (current !== session) return;
      const socket = new WebSocket('wss://' + location.host + '/play', protocol);
      session.socket = socket;
      socket.onopen = () => {
        send(session, { type: 'offer', sdp: peer.localDescription.sdp, compatible, source,
          hdr: typeof matchMedia === 'function' && matchMedia('(dynamic-range: high)').matches });
        secret = '';
        watch(session);
      };
      socket.onmessage = async event => {
        if (current !== session) return;
        try {
          const message = JSON.parse(event.data);
          if (message.type === 'answer') await peer.setRemoteDescription({ type: 'answer', sdp: message.sdp });
          else if (message.type === 'compatibility' && !compatible && !session.playing && session.secret) {
            const fallback = session.secret;
            end(session, 'Reconnecting with compatible video…');
            await play(fallback, true);
          } else if (message.type === 'error' || message.type === 'compatibility') end(session, message.message);
        } catch (_) {
          end(session, 'Could not negotiate the media connection.');
        }
      };
      socket.onclose = () => end(session, 'Disconnected.');
      let ticks = 0;
      session.timer = setInterval(() => {
        controller(session);
        if (++ticks === 300) {
          ticks = 0;
          send(session, { type: 'ping' });
        }
      }, 33);
    } catch (_) {
      end(session, 'Could not start the media connection.');
    }
  }
  game.addEventListener('click', () => game.play().catch(() => {}));
  disconnect.addEventListener('click', () => { if (current) end(current, 'Disconnected.'); });
  game.addEventListener('blur', () => { if (current) release(current); });
  window.addEventListener('blur', () => { if (current) release(current); });
  document.addEventListener('visibilitychange', () => { if (current && document.hidden) release(current); });
  window.addEventListener('pagehide', () => { if (current) end(current, 'Disconnected.'); });

  function hid(code) {
    if (/^Key[A-Z]$/.test(code)) return code.charCodeAt(3) - 61;
    if (/^Digit[1-9]$/.test(code)) return Number(code.slice(-1)) + 29;
    return { Digit0: 39, Enter: 40, Backspace: 42, Space: 44, ArrowRight: 79, ArrowLeft: 80,
      ArrowDown: 81, ArrowUp: 82, ControlLeft: 224, ShiftLeft: 225, AltLeft: 226,
      ControlRight: 228, ShiftRight: 229, AltRight: 230 }[code];
  }
  game.addEventListener('keydown', event => {
    if (!current || !current.playing) return;
    const usage = hid(event.code);
    if (!usage) return;
    event.preventDefault();
    if (!current.keys.has(usage)) {
      current.keys.add(usage);
      send(current, { type: 'key', usage, down: true });
    }
  });
  game.addEventListener('keyup', event => {
    const usage = hid(event.code);
    if (current && current.keys.delete(usage)) {
      event.preventDefault();
      send(current, { type: 'key', usage, down: false });
    }
  });
})();
