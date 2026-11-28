/* GOGO Connect preview — state machine mirroring ScooterStore.swift.
   Same field names, same optimistic-update + rollback behaviour. */

const GEAR_LABEL = { 1: 'L', 2: 'M', 3: 'H' };
const REGEN_TITLE = { 0: 'Low', 1: 'Medium', 2: 'High' };

const state = {
  connection: 'connected',
  protocolVersion: 1,
  name: 'GOGO One',
  locked: true,
  gear: 2,
  headlight: false,
  battery: 84,
  rangeKm: 38.6,
  odometerKm: 663,
  rideSeconds: 134640,
  zeroStart: false,
  regen: 1,
  unit: 'imperial',
  faults: [],
  busy: false,
  email: null,
  scooterImage: null,
  profileImage: null,
  transport: 'Demo',
  signedIn: false,
  demo: false
};

/* What the scooter itself has stored - the "device truth" the settings screen
   reads back when you tap "Read values from scooter". */
const device = {
  zeroStart: false,
  regen: 1,
  unit: 'metric'
};

const STORAGE = {
  unit: 'gogo.unit',
  name: 'gogo.scooterName',
  zeroStart: 'gogo.zeroStart',
  regen: 'gogo.regen',
  image: 'gogo.scooterImage',
  profileImage: 'gogo.profileImage',
  transport: 'gogo.transport',
  signedIn: 'gogo.signedIn',
  demo: 'gogo.demo'
};

const $ = (id) => document.getElementById(id);
const el = (tag, className, text) => {
  const node = document.createElement(tag);
  if (className) node.className = className;
  if (text !== undefined) node.textContent = text;
  return node;
};

/* --------------------------------------------------------------- format -- */

function distance(km) {
  return state.unit === 'imperial' ? km * 0.621371 : km;
}
function distanceSuffix() {
  return state.unit === 'imperial' ? 'mi' : 'km';
}
function formatDistance(km, digits = 0) {
  return `${distance(km).toFixed(digits)} ${distanceSuffix()}`;
}
function formatRideTime(seconds) {
  const hours = seconds / 3600;
  return `${hours >= 100 ? hours.toFixed(0) : hours.toFixed(1)} h`;
}
function batteryClass(percent) {
  if (percent >= 80) return 'is-good';
  if (percent >= 20) return 'is-low';
  return 'is-critical';
}

/* ---------------------------------------------------------------- render -- */

function render() {
  const connected = state.connection === 'connected';

  // top bar
  $('scooter-name').textContent = state.name;
  $('range').textContent = formatDistance(state.rangeKm);
  $('battery-fill').style.width = `${Math.max(2, state.battery)}%`;
  $('battery-chip').className = `glass chip battery ${batteryClass(state.battery)}`;
  $('bt').className = `glass chip bt ${connected ? 'is-connected' : ''}`;
  $('bell-badge').textContent = String(Math.min(state.faults.length, 9));
  $('bell-badge').classList.toggle('is-hidden', state.faults.length === 0);
  $('bell').classList.toggle('has-alerts', state.faults.length > 0);

  // lock
  const lock = $('lock');
  lock.className = `lock ${state.locked ? 'is-locked' : ''} ${state.busy ? 'is-busy' : ''}`;
  lock.setAttribute('aria-pressed', String(state.locked));
  $('lock-icon').textContent = state.locked ? 'lock' : 'lock_open';

  // metrics
  $('ride-time').textContent = formatRideTime(state.rideSeconds);
  $('odometer').textContent = formatDistance(state.odometerKm);
  $('gear-value').textContent = GEAR_LABEL[state.gear];
  $('headlight-value').textContent = state.headlight ? 'On' : 'Off';
  $('headlight-icon').style.color = state.headlight ? 'var(--color-green)' : 'var(--color-textDim)';
  $('headlight').classList.toggle('is-on', state.headlight);

  // settings
  $('settings-status').textContent = connected ? `Connected to ${state.name}` : 'Not connected';
  $('settings-status').classList.toggle('is-offline', !connected);
  if (document.activeElement !== $('name-input')) $('name-input').value = state.name;
  $('zero-start').setAttribute('aria-checked', String(state.zeroStart));
  document.querySelectorAll('#regen button').forEach((button) => {
    button.classList.toggle('is-selected', Number(button.dataset.value) === state.regen);
  });
  document.querySelectorAll('#units button').forEach((button) => {
    button.classList.toggle('is-selected', button.dataset.value === state.unit);
  });

  // scooter image: custom photo wins over the bundled render
  const hero = $('hero-scooter');
  if (hero) {
    const src = state.scooterImage || 'img/scooter-hero.png';
    if (hero.getAttribute('src') !== src) hero.setAttribute('src', src);
  }
  $('photo-action').textContent = state.scooterImage ? 'Change' : 'Choose';
  $('transport-label').textContent = state.transport;

  // profile photo: fills the avatar + tab-bar avatar when set
  const hasProfile = Boolean(state.profileImage);
  const avatarImg = $('avatar-img');
  const avatarIcon = $('avatar-icon');
  if (avatarImg && avatarIcon) {
    if (hasProfile) avatarImg.src = state.profileImage;
    avatarImg.classList.toggle('is-hidden', !hasProfile);
    avatarIcon.classList.toggle('is-hidden', hasProfile);
  }
  const tabImg = $('tab-avatar-img');
  const tabIcon = $('tab-avatar-icon');
  if (tabImg && tabIcon) {
    if (hasProfile) tabImg.src = state.profileImage;
    tabImg.classList.toggle('is-hidden', !hasProfile);
    tabIcon.classList.toggle('is-hidden', hasProfile);
  }

  // profile
  $('info-name').textContent = state.name;
  $('info-bt').textContent = connected ? 'Connected' : 'Disconnected';
  $('info-protocol').textContent = `v${state.protocolVersion}`;
  $('info-gear').textContent = GEAR_LABEL[state.gear];
  $('info-battery').textContent = `${state.battery} %`;
  $('info-zero').textContent = state.zeroStart ? 'On' : 'Off';
  $('info-regen').textContent = REGEN_TITLE[state.regen];
  $('profile-email').textContent = state.signedIn ? (state.email || 'GOGO account') : 'Demo scooter';
  $('profile-sub').textContent = state.signedIn
    ? 'GOGO account'
    : 'No account — simulated scooter';
  const authBtn = $('auth-btn');
  authBtn.textContent = state.signedIn ? 'Sign out' : 'Sign in';
  authBtn.classList.toggle('is-secondary', state.signedIn);

  // login gate
  const gateOpen = !state.signedIn && !state.demo;
  $('gate').classList.toggle('is-hidden', !gateOpen);
  $('screen').classList.toggle('is-gated', gateOpen);

  // faults
  const list = $('fault-list');
  list.innerHTML = '';
  state.faults.forEach((fault) => {
    const item = el('li');
    item.append(el('span', 'fault-code', `E${fault.code}`));
    const copy = el('div', 'fault-copy');
    copy.append(el('strong', '', 'Reported by the controller'), el('span', '', fault.time));
    item.append(copy);
    list.append(item);
  });
  $('fault-empty').classList.toggle('is-hidden', state.faults.length > 0);
  list.classList.toggle('is-hidden', state.faults.length === 0);

  // inspector
  $('state-view').textContent = JSON.stringify(
    {
      connection: state.connection,
      locked: state.locked,
      gear: GEAR_LABEL[state.gear],
      headlight: state.headlight,
      battery: state.battery,
      rangeKm: Number(state.rangeKm.toFixed(1)),
      unit: state.unit,
      zeroStart: state.zeroStart,
      regen: REGEN_TITLE[state.regen],
      faults: state.faults.map((f) => f.code)
    },
    null,
    2
  );
}
/* --------------------------------------------------------------- actions -- */

const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

let toastTimer;
function toast(message) {
  const node = $('toast');
  if (!node) return;
  node.textContent = message;
  node.classList.add('is-visible');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => node.classList.remove('is-visible'), 1800);
}

function persist(key, value) {
  try {
    localStorage.setItem(key, typeof value === 'string' ? value : JSON.stringify(value));
  } catch (error) {
    /* storage full or blocked - the in-memory value still applies */
  }
}

function flashOffline() {
  const chip = $('bt');
  chip.style.boxShadow = '0 0 0 2px rgba(239, 76, 92, .8)';
  toast('Scooter is not connected');
  setTimeout(() => { chip.style.boxShadow = ''; }, 650);
}

/**
 * Mirrors ScooterStore.perform: optimistic update, simulated write, then a
 * confirmation. `message` is what the user sees once the scooter acked.
 */
async function withBusy(apply, message) {
  if (state.connection !== 'connected') {
    flashOffline();
    return false;
  }
  state.busy = true;
  render();
  apply();
  await wait(260);
  state.busy = false;
  render();
  if (message) toast(message);
  return true;
}

function toggleLock() {
  withBusy(() => { state.locked = !state.locked; }, state.locked ? 'Unlocked' : 'Locked');
}

function cycleGear() {
  const next = state.gear === 3 ? 1 : state.gear + 1;
  withBusy(() => { state.gear = next; }, `Gear ${GEAR_LABEL[next]}`);
}

function toggleHeadlight() {
  withBusy(() => { state.headlight = !state.headlight; }, state.headlight ? 'Headlight on' : 'Headlight off');
}

function setZeroStart(value) {
  withBusy(() => {
    state.zeroStart = value;
    device.zeroStart = value;
    persist(STORAGE.zeroStart, value ? '1' : '0');
  }, value ? 'Zero start enabled' : 'Zero start disabled');
}

function setRegen(level) {
  withBusy(() => {
    state.regen = level;
    device.regen = level;
    persist(STORAGE.regen, String(level));
  }, `Regenerative: ${REGEN_TITLE[level]}`);
}

function setUnit(unit) {
  withBusy(() => {
    state.unit = unit;
    device.unit = unit;
    persist(STORAGE.unit, unit);
  }, unit === 'imperial' ? 'Units: imperial (mi)' : 'Units: metric (km)');
}

function rename(name) {
  const trimmed = name.trim();
  if (!trimmed || trimmed === state.name) return;
  state.name = trimmed;
  persist(STORAGE.name, trimmed);
  render();
  toast('Name saved on this iPhone');
}

/** Re-reads the values the scooter has stored (settings read-on-connect path). */
function syncFromScooter() {
  if (state.connection !== 'connected') {
    flashOffline();
    return;
  }
  state.zeroStart = device.zeroStart;
  state.regen = device.regen;
  state.unit = device.unit;
  render();
  toast('Values read from scooter');
}

/** Pairing (mirrors PairScooterView: the scooter is addressed by its iOS id). */
function pairScooter(name) {
  state.transport = 'Bluetooth';
  state.name = name;
  persist(STORAGE.transport, state.transport);
  persist(STORAGE.name, name);
  render();
  closeSheet('pair-scrim');
  toast(`Paired ${name}`);
}

/** Sign-in gate (mirrors LoginGateView). Simulated in the browser preview. */
function gateSignIn() {
  const email = $('gate-email').value.trim();
  const password = $('gate-password').value;
  const error = $('gate-error');
  error.classList.add('is-hidden');

  if (!email.includes('@') || !email.includes('.')) {
    error.textContent = 'Enter a valid email address.';
    error.classList.remove('is-hidden');
    return;
  }
  if (!password) {
    error.textContent = 'Enter your password.';
    error.classList.remove('is-hidden');
    return;
  }

  state.signedIn = true;
  state.demo = false;
  state.email = email;
  persist(STORAGE.signedIn, '1');
  persist(STORAGE.demo, '0');
  persist('gogo.accountEmail', email);
  setTab('home');
  render();
  toast(`Signed in as ${email}`);
}

function useDemoScooter() {
  state.demo = true;
  state.signedIn = false;
  state.transport = 'Demo';
  persist(STORAGE.demo, '1');
  persist(STORAGE.signedIn, '0');
  persist(STORAGE.transport, 'Demo');
  setTab('home');
  render();
  toast('Demo scooter ready');
}

function signOut() {
  state.signedIn = false;
  state.demo = false;
  state.email = null;
  persist(STORAGE.signedIn, '0');
  persist(STORAGE.demo, '0');
  render();
  toast('Signed out');
}

/** Generic image picker: downscales to `maxSide` px and returns a JPEG data URL. */
function pickImage(maxSide, onReady) {
  const input = document.createElement('input');
  input.type = 'file';
  input.accept = 'image/*';
  input.addEventListener('change', () => {
    const file = input.files && input.files[0];
    if (!file) return;
    const reader = new FileReader();
    reader.onload = () => {
      const image = new Image();
      image.onload = () => {
        const scale = Math.min(1, maxSide / Math.max(image.width, image.height));
        const canvas = document.createElement('canvas');
        canvas.width = Math.round(image.width * scale);
        canvas.height = Math.round(image.height * scale);
        canvas.getContext('2d').drawImage(image, 0, 0, canvas.width, canvas.height);
        onReady(canvas.toDataURL('image/jpeg', 0.85));
      };
      image.src = reader.result;
    };
    reader.readAsDataURL(file);
  });
  input.click();
}

/** Scooter hero photo (max 900 px, like the app's 1600 px cap). */
function pickScooterImage() {
  pickImage(900, (dataUrl) => {
    state.scooterImage = dataUrl;
    persist(STORAGE.image, dataUrl);
    render();
    toast('Scooter image saved');
  });
}

/** Profile picture (max 512 px, like ScooterStore.setProfileImage). */
function pickProfileImage() {
  pickImage(512, (dataUrl) => {
    state.profileImage = dataUrl;
    persist(STORAGE.profileImage, dataUrl);
    render();
    toast('Profile photo saved');
  });
}


/* ------------------------------------------------------------------ tabs -- */

function setTab(tab) {
  document.querySelectorAll('.tab').forEach((button) => {
    const active = button.dataset.tab === tab;
    button.classList.toggle('is-selected', active);
    button.setAttribute('aria-selected', String(active));
  });
  document.querySelectorAll('.tab-screen').forEach((screen) => {
    screen.classList.toggle('is-active', screen.id === `tab-${tab}`);
  });
}

/* ---------------------------------------------------------------- sheets -- */

function openSheet(id) { $(id).classList.remove('is-hidden'); }
function closeSheet(id) { $(id).classList.add('is-hidden'); }

/* ------------------------------------------------------------------ wire -- */

$('gate-signin').addEventListener('click', gateSignIn);
$('gate-demo').addEventListener('click', useDemoScooter);
$('gate-password').addEventListener('keydown', (event) => {
  if (event.key === 'Enter') gateSignIn();
});

$('lock').addEventListener('click', toggleLock);
$('gear').addEventListener('click', cycleGear);
$('headlight').addEventListener('click', toggleHeadlight);
$('bell').addEventListener('click', () => openSheet('fault-scrim'));
$('fault-close').addEventListener('click', () => closeSheet('fault-scrim'));

document.querySelectorAll('.tab').forEach((button) => {
  button.addEventListener('click', () => setTab(button.dataset.tab));
});

$('zero-start').addEventListener('click', () => setZeroStart(!state.zeroStart));

document.querySelectorAll('#regen button').forEach((button) => {
  button.addEventListener('click', () => setRegen(Number(button.dataset.value)));
});

document.querySelectorAll('#units button').forEach((button) => {
  button.addEventListener('click', () => setUnit(button.dataset.value));
});

$('name-input').addEventListener('change', (event) => rename(event.target.value));
$('name-input').addEventListener('blur', (event) => rename(event.target.value));

$('photo-row').addEventListener('click', pickScooterImage);
$('avatar').addEventListener('click', pickProfileImage);
$('sync-row').addEventListener('click', syncFromScooter);

$('transport-row').addEventListener('click', () => openSheet('pair-scrim'));
$('pair-close').addEventListener('click', () => closeSheet('pair-scrim'));
document.querySelectorAll('.pair-device').forEach((node) => {
  node.addEventListener('click', () => {
    pairScooter(node.dataset.name);
    closeSheet('pair-scrim');
  });
});
$('use-demo').addEventListener('click', () => {
  useDemoScooter();
  closeSheet('pair-scrim');
});

$('auth-btn').addEventListener('click', () => {
  if (state.signedIn) {
    signOut();
  } else {
    state.demo = false;
    persist(STORAGE.demo, '0');
    render();
  }
});

document.addEventListener('keydown', (event) => {
  if (event.key === 'Escape') {
    closeSheet('fault-scrim');
    closeSheet('pair-scrim');
  }
});

/* ------------------------------------------------------------- inspector -- */

$('sim-bt').addEventListener('change', (event) => {
  state.connection = event.target.checked ? 'connected' : 'disconnected';
  render();
});

$('sim-battery').addEventListener('input', (event) => {
  state.battery = Number(event.target.value);
  $('sim-battery-value').textContent = `${state.battery}%`;
  render();
});

$('sim-range').addEventListener('input', (event) => {
  state.rangeKm = Number(event.target.value);
  $('sim-range-value').textContent = state.rangeKm.toFixed(1);
  render();
});

$('sim-fault').addEventListener('click', () => {
  state.faults.unshift({ code: '1B', time: new Date().toLocaleString() });
  render();
});

$('sim-reset').addEventListener('click', () => {
  state.connection = 'connected';
  state.locked = true;
  state.gear = 2;
  state.headlight = false;
  state.battery = 84;
  state.rangeKm = 38.6;
  state.zeroStart = false;
  state.regen = 1;
  state.unit = 'imperial';
  state.faults = [];
  state.email = null;
  state.name = 'GOGO One';
  $('sim-bt').checked = true;
  $('sim-battery').value = '84';
  $('sim-battery-value').textContent = '84%';
  $('sim-range').value = '38.6';
  $('sim-range-value').textContent = '38.6';
  localStorage.removeItem(STORAGE.unit);
  localStorage.removeItem(STORAGE.name);
  localStorage.removeItem(STORAGE.zeroStart);
  localStorage.removeItem(STORAGE.regen);
  localStorage.removeItem(STORAGE.image);
  localStorage.removeItem(STORAGE.profileImage);
  localStorage.removeItem(STORAGE.transport);
  localStorage.removeItem(STORAGE.signedIn);
  localStorage.removeItem(STORAGE.demo);
  localStorage.removeItem('gogo.accountEmail');
  device.zeroStart = false;
  device.regen = 1;
  device.unit = 'metric';
  state.scooterImage = null;
  state.profileImage = null;
  state.transport = 'Demo';
  state.signedIn = false;
  state.demo = false;
  state.email = null;
  render();
});

/* ------------------------------------------------------------------ init -- */

(function init() {
  const savedUnit = localStorage.getItem(STORAGE.unit);
  if (savedUnit === 'imperial' || savedUnit === 'metric') {
    state.unit = savedUnit;
    device.unit = savedUnit;
  }
  const savedName = localStorage.getItem(STORAGE.name);
  if (savedName) state.name = savedName;
  const savedZero = localStorage.getItem(STORAGE.zeroStart);
  if (savedZero === '1' || savedZero === '0') {
    state.zeroStart = savedZero === '1';
    device.zeroStart = state.zeroStart;
  }
  const savedRegen = localStorage.getItem(STORAGE.regen);
  if (savedRegen !== null && REGEN_TITLE[savedRegen] !== undefined) {
    state.regen = Number(savedRegen);
    device.regen = state.regen;
  }
  const savedImage = localStorage.getItem(STORAGE.image);
  if (savedImage) state.scooterImage = savedImage;
  const savedProfile = localStorage.getItem(STORAGE.profileImage);
  if (savedProfile) state.profileImage = savedProfile;
  const savedTransport = localStorage.getItem(STORAGE.transport);
  if (savedTransport === 'Bluetooth' || savedTransport === 'Demo') state.transport = savedTransport;
  state.signedIn = localStorage.getItem(STORAGE.signedIn) === '1';
  state.demo = localStorage.getItem(STORAGE.demo) === '1';
  const savedEmail = localStorage.getItem('gogo.accountEmail');
  if (savedEmail) state.email = savedEmail;
  setTab('home');
  render();
})();

