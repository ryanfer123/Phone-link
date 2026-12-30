const $ = (selector, root = document) => root.querySelector(selector);
const $$ = (selector, root = document) => [...root.querySelectorAll(selector)];
const calm = matchMedia('(prefers-reduced-motion: reduce)');
const NS = 'http://www.w3.org/2000/svg';

const icon = (name) => {
  const svg = document.createElementNS(NS, 'svg');
  svg.setAttribute('aria-hidden', 'true');
  const use = document.createElementNS(NS, 'use');
  use.setAttribute('href', `#s-${name}`);
  svg.append(use);
  return svg;
};
const make = (tag, className, text) => {
  const node = document.createElement(tag);
  if (className) node.className = className;
  if (text) node.textContent = text;
  return node;
};
const goTo = (id) => {
  const target = document.getElementById(id);
  target.scrollIntoView({ behavior: calm.matches ? 'auto' : 'smooth' });
  const heading = $('h1, h2', target);
  heading.tabIndex = -1;
  heading.focus({ preventScroll: true });
};

/* Set once the visitor uses a control, so the scroll demo never fights them. */
let touched = false;

/* Quick Find, as in the app: commands and recent messages first, then ranked matches in every group.
   Here its results act on this page. */
const row = (n) => () => { openRow($$('.row')[n]); goTo('notifications'); };
const things = [
  { group: 'Actions', title: 'Find Phone', hint: 'Ring your Galaxy', icon: 'bell', run: () => { goTo('control'); setRing(true); } },
  { group: 'Actions', title: 'Send Files to Phone…', icon: 'file', words: 'finder drop', run: () => { goTo('control'); sendFile(); } },
  { group: 'Actions', title: 'Do Not Disturb', hint: 'Turn on', icon: 'moon', words: 'quiet mute', run: () => { goTo('control'); setQuiet(true); } },
  { group: 'Actions', title: 'Photos', hint: 'See the Drive gallery', icon: 'photo', later: true, words: 'drive gallery pictures', run: () => goTo('photos') },
  { group: 'Actions', title: 'Set Up Your Phone', icon: 'phone', later: true, words: 'connect pair install', run: () => goTo('setup') },
  { group: 'Actions', title: 'Download Phone Link', hint: 'Version 0.9.0', icon: 'down', later: true, words: 'install mac dmg', run: () => goTo('download') },
  { group: 'Messages', title: 'Maya Chen', hint: 'Are we still on for Saturday morning? I can bring the camera.', face: 'MC', run: row(0) },
  { group: 'Messages', title: 'Sam Rivera', hint: 'Train is at 7:40', face: 'SR', run: row(3) },
  { group: 'Contacts', title: 'Maya Chen', face: 'MC', later: true, run: row(0) },
  { group: 'Contacts', title: 'Mateo Cruz', face: 'MC', later: true, run: () => goTo('notifications') },
  { group: 'Contacts', title: 'Sam Rivera', face: 'SR', later: true, run: row(3) },
  { group: 'Apps', title: 'Maps', icon: 'map', tone: 'green', later: true, run: row(4) },
  { group: 'Apps', title: 'Calendar', icon: 'calendar', tone: 'red', later: true, run: row(1) },
  { group: 'Apps', title: 'Music', icon: 'music', tone: 'orange', later: true, run: () => goTo('control') },
  { group: 'Notifications', title: 'Design review', hint: 'Starts in 15 minutes, Room 4', icon: 'calendar', tone: 'red', later: true, run: row(1) },
  { group: 'Notifications', title: 'Your parcel arrives today', hint: 'Between 2 and 4 PM', icon: 'box', tone: 'orange', later: true, run: row(2) },
];
const score = (thing, words) => {
  const title = thing.title.toLowerCase();
  const all = `${title} ${thing.hint || ''} ${thing.words || ''}`.toLowerCase();
  if (!words.every((w) => all.includes(w))) return 0;
  if (title.startsWith(words[0])) return 3;
  return title.includes(words[0]) ? 2 : 1;
};

let finders = 0;
function buildFind(root, done = () => {}) {
  const id = `find-${finders++}`;
  const top = make('div', 'find-top');
  const input = make('input');
  Object.assign(input, { type: 'text', placeholder: 'Search your phone', autocomplete: 'off', spellcheck: false });
  for (const [name, value] of Object.entries({ role: 'combobox', 'aria-label': 'Search your phone', 'aria-expanded': 'true', 'aria-controls': id, 'aria-autocomplete': 'list', autocapitalize: 'off' })) input.setAttribute(name, value);
  top.append(icon('search'), input);
  const list = make('div', 'find-list');
  list.id = id;
  list.setAttribute('role', 'listbox');
  list.setAttribute('aria-label', 'Results');
  const none = make('p', 'find-none');
  const said = make('p', 'sr');
  said.setAttribute('role', 'status');
  const keys = make('p', 'find-keys');
  keys.setAttribute('aria-hidden', 'true');
  for (const [key, text] of [['↑↓', 'Select'], ['↩', 'Open']]) { const part = make('span'); part.append(make('b', '', key), text); keys.append(part); }
  list.tabIndex = -1;
  root.replaceChildren(top, list, none, keys, said);

  let options = [];
  let at = 0;
  const select = (n, scroll = true) => {
    at = n;
    options.forEach((o, i) => o.node.setAttribute('aria-selected', String(i === at)));
    const current = options[at]?.node;
    if (!current) { input.removeAttribute('aria-activedescendant'); return; }
    input.setAttribute('aria-activedescendant', current.id);
    if (scroll) {
      const a = current.getBoundingClientRect(), b = list.getBoundingClientRect();
      if (a.top < b.top + 30) list.scrollTop -= b.top + 30 - a.top;
      if (a.bottom > b.bottom) list.scrollTop += a.bottom - b.bottom;
    }
  };
  const open = (n) => { const chosen = options[n]; if (chosen) { touched = true; done(); chosen.thing.run(); } };
  const draw = () => {
    const words = input.value.toLowerCase().trim().split(/\s+/).filter(Boolean);
    const found = words.length
      ? things.map((thing) => ({ thing, rank: score(thing, words) })).filter((x) => x.rank).sort((a, b) => b.rank - a.rank).map((x) => x.thing)
      : things.filter((thing) => !thing.later);
    const groups = Map.groupBy ? Map.groupBy(found, (t) => t.group) : found.reduce((m, t) => m.set(t.group, [...(m.get(t.group) || []), t]), new Map());
    const order = ['Actions', 'Messages', 'Contacts', 'Apps', 'Notifications'].filter((g) => groups.has(g));
    options = [];
    list.replaceChildren(...order.map((name) => {
      const group = make('div', 'find-group');
      group.setAttribute('role', 'group');
      const title = make('p', '', name);
      title.id = `${id}-${name}`;
      group.setAttribute('aria-labelledby', title.id);
      group.append(title);
      for (const thing of groups.get(name)) {
        const node = make('div', 'find-row');
        node.id = `${id}-${options.length}`;
        node.setAttribute('role', 'option');
        const face = make('span', thing.face ? 'face' : `face app ${thing.tone || ''}`, thing.face);
        face.setAttribute('aria-hidden', 'true');
        if (thing.icon) face.append(icon(thing.icon));
        const text = make('span', 'find-text');
        text.append(make('b', '', thing.title));
        if (thing.hint) text.append(make('span', '', thing.hint));
        node.append(face, text);
        const n = options.length;
        node.addEventListener('pointermove', () => { if (at !== n) select(n, false); });
        node.addEventListener('click', () => open(n));
        options.push({ thing, node });
        group.append(node);
      }
      return group;
    }));
    none.textContent = options.length ? '' : `No results for “${input.value.trim()}”`;
    said.textContent = words.length ? (options.length ? `${options.length} results` : 'No results') : '';
    list.scrollTop = 0;
    select(0, false);
  };
  input.addEventListener('input', draw);
  input.addEventListener('keydown', (event) => {
    if (event.isComposing || !options.length && event.key !== 'Escape') return;
    if (event.key === 'ArrowDown') select(Math.min(at + 1, options.length - 1));
    else if (event.key === 'ArrowUp') select(Math.max(at - 1, 0));
    else if (event.key === 'Enter') open(at);
    else if (event.key === 'Escape' && input.value) { input.value = ''; draw(); }
    else return;
    event.preventDefault();
  });
  draw();
  return { input, search(text) { input.value = text; draw(); } };
}

const dialog = $('[data-dialog]');
const hero = buildFind($('.stage [data-find]'));
const floating = buildFind($('[data-find]', dialog), () => dialog.close());
addEventListener('keydown', (event) => {
  if (event.key.toLowerCase() !== 'k' || !(event.metaKey || event.ctrlKey) || event.shiftKey || event.altKey) return;
  event.preventDefault();
  if (dialog.open) { dialog.close(); return; }
  floating.search('');
  dialog.showModal();
  floating.input.focus();
});
dialog.addEventListener('click', (event) => { if (event.target === dialog) dialog.close(); });
$$('[data-try]').forEach((button) => button.addEventListener('click', () => {
  hero.search(button.dataset.try);
  if (matchMedia('(hover: hover)').matches) hero.input.focus();
}));

/* Notifications: one open at a time. */
function openRow(row) {
  $$('.row').forEach((other) => {
    const on = other === row;
    other.classList.toggle('open', on);
    $('button', other).setAttribute('aria-expanded', String(on));
    $('.detail', other).hidden = !on;
  });
}
$$('.row > button').forEach((button) => button.addEventListener('click', () => openRow(button.parentElement)));
$('[data-reply]').addEventListener('submit', (event) => {
  event.preventDefault();
  const field = $('input', event.target);
  const text = field.value.trim();
  if (!text) { field.focus(); return; }
  const sent = $('.sent');
  sent.replaceChildren(make('span', 'sr', 'You replied: '), text);
  sent.classList.remove('pop');
  void sent.offsetWidth;
  sent.classList.add('pop');
  field.value = '';
});

/* The Overview panel answers to the controls beside it. */
const battery = $('[data-battery]');
const banner = $('[data-banner]');
let bannerTimer;
const say = (title, text, live = true) => {
  banner.setAttribute('aria-live', live ? 'polite' : 'off');
  banner.replaceChildren(make('b', '', title), make('span', '', text));
  banner.classList.add('shown');
  clearTimeout(bannerTimer);
  bannerTimer = setTimeout(() => banner.classList.remove('shown'), 6000);
};
let before = Number(battery.value);
const level = () => Number($('[name=level]:checked').value);
const showLevel = (live = true) => {
  const now = Number(battery.value);
  $$('[data-level]').forEach((node) => { node.textContent = `${now}%`; });
  $('[data-arc]').style.strokeDasharray = `${now} 100`;
  $('[data-state]').textContent = now === 100 ? 'Fully charged' : 'Charging';
  if (level() && before < level() && now >= level()) say(now === 100 ? 'Galaxy S26 Is Fully Charged' : `Galaxy S26 Is Charged to ${now}%`, 'You can unplug it now.', live);
  before = now;
};
battery.addEventListener('input', () => showLevel());
$('[data-arc]').style.strokeDasharray = `${before} 100`;

const tile = (name, on, text) => {
  const node = $(`[data-tile=${name}]`);
  node.classList.toggle('on', on);
  $('span', node).textContent = text;
};
const dnd = $('[data-dnd]');
function setQuiet(on) { dnd.setAttribute('aria-checked', String(on)); tile('dnd', on, on ? 'On' : 'Off'); }
dnd.addEventListener('click', () => setQuiet(dnd.getAttribute('aria-checked') !== 'true'));

const ring = $('[data-ring]');
let ringTimer;
function setRing(on) {
  clearTimeout(ringTimer);
  ring.setAttribute('aria-pressed', String(on));
  ring.textContent = on ? 'Stop ringing' : 'Ring phone';
  tile('ring', on, on ? 'Ringing' : 'Ring it');
  $('[data-overview]').classList.toggle('ringing', on);
  if (on) ringTimer = setTimeout(() => setRing(false), 8000);
}
ring.addEventListener('click', () => setRing(ring.getAttribute('aria-pressed') !== 'true'));

const transfer = $('[data-transfer]');
let sendTimer;
function sendFile(live = true) {
  clearTimeout(sendTimer);
  transfer.hidden = false;
  transfer.classList.remove('done');
  $('[data-progress]').textContent = 'Sending to Galaxy S26';
  void transfer.offsetWidth;
  transfer.classList.add('going');
  sendTimer = setTimeout(() => {
    transfer.classList.replace('going', 'done');
    $('[data-progress]').textContent = 'Sent to Galaxy S26';
    say('File Sent', 'Itinerary.pdf is on your Galaxy S26.', live);
  }, calm.matches ? 100 : 1500);
}
$('[data-send]').addEventListener('click', () => sendFile());

/* Scrolling: each control plays once when it reaches the middle of the screen. */
const charge = () => {
  const start = performance.now();
  const from = Number(battery.value);
  const step = (time) => {
    if (touched) return;
    battery.value = Math.round(from + (80 - from) * Math.min(Math.max(time - start, 0) / 1100, 1));
    showLevel(false);
    if (Number(battery.value) < 80) requestAnimationFrame(step);
  };
  if (from < 80) requestAnimationFrame(step);
};
const ringBriefly = () => { setRing(true); setTimeout(() => { if (!touched) setRing(false); }, 2600); };
const plays = [charge, () => sendFile(false), () => setQuiet(true), ringBriefly];
const controls = $('.control');
const blocks = $$('.block');
for (const type of ['pointerdown', 'keydown', 'input']) controls.addEventListener(type, () => { touched = true; });
if ('IntersectionObserver' in window && !calm.matches) {
  const timers = new Map();
  const middle = new IntersectionObserver((entries) => entries.forEach(({ target, isIntersecting }) => {
    clearTimeout(timers.get(target));
    if (!isIntersecting) return;
    timers.set(target, setTimeout(() => {
      if (touched || controls.contains(document.activeElement)) return;
      middle.unobserve(target);
      plays[blocks.indexOf(target)]();
    }, 90));
  }), { rootMargin: '-46% 0px -46% 0px' });
  blocks.forEach((block) => middle.observe(block));
}

const size = $('[data-size]');
const gallery = $('[data-gallery]');
size.addEventListener('input', () => { gallery.dataset.gallery = size.value; });
gallery.dataset.gallery = size.value;

/* Questions: one answer open at a time; on wide screens it sits beside the list. */
const answers = $$('[data-qa] details');
const wide = matchMedia('(min-width: 60em)');
answers.forEach((item) => {
  $('summary', item).addEventListener('click', (event) => {
    if (wide.matches && item.open) event.preventDefault();
  });
  item.addEventListener('toggle', () => { if (item.open) answers.forEach((other) => { if (other !== item) other.open = false; }); });
});

$('[data-copy]').addEventListener('click', async ({ currentTarget: button }) => {
  try {
    await navigator.clipboard.writeText($('#sum').textContent);
    button.textContent = 'Copied';
  } catch {
    getSelection().selectAllChildren($('#sum'));
    button.textContent = 'Selected';
  }
  setTimeout(() => { button.textContent = 'Copy'; }, 2000);
});

/* Entrances, once. Anything on screen is shown even if the observer never fires. */
const waiting = $$('[data-reveal]');
const show = (node) => node.classList.add('is-in');
if ('IntersectionObserver' in window) {
  const watch = new IntersectionObserver((entries) => entries.forEach((entry) => {
    if (entry.isIntersecting) { show(entry.target); watch.unobserve(entry.target); }
  }), { rootMargin: '0px 0px -8% 0px', threshold: 0.05 });
  waiting.forEach((node) => watch.observe(node));
} else waiting.forEach(show);

/* An invitation to test other Galaxy phones. It never blocks the page, comes up by itself once per visitor,
   and waits until it would cover neither the download button nor Quick Find. The footer opens it again. */
const invite = $('#invite');
if (typeof invite.showPopover === 'function') {
  const key = 'phonelink.test-invite.v1';
  const opener = $('[data-invite-open]');
  let seen = false;
  try { seen = localStorage.getItem(key) === 'seen'; } catch { /* Storage is off: once per page. */ }
  const showInvite = () => {
    seen = true;
    try { localStorage.setItem(key, 'seen'); } catch { /* As above. */ }
    invite.showPopover();
  };
  invite.hidden = false;
  opener.setAttribute('aria-controls', invite.id);
  opener.setAttribute('aria-expanded', 'false');
  opener.setAttribute('role', 'button');
  opener.addEventListener('click', (event) => {
    if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
    event.preventDefault();
    if (!invite.matches(':popover-open')) showInvite();
    $('button', invite).focus({ preventScroll: true });
  });
  opener.addEventListener('keydown', (event) => {
    if (event.key !== ' ') return;
    event.preventDefault();
    opener.click();
  });
  invite.addEventListener('toggle', () => opener.setAttribute('aria-expanded', String(invite.matches(':popover-open'))));
  $('[data-invite-get]').addEventListener('click', (event) => {
    event.preventDefault();
    invite.hidePopover();
    goTo('download');
  });
  const offer = () => {
    if (seen || location.hash) { removeEventListener('scroll', offer); return; }
    const top = innerHeight - 270;
    const clear = [$('.act'), $('.try')].every((node) => node.getBoundingClientRect().bottom < top);
    if (!clear || document.hidden || dialog.open || document.activeElement !== document.body) return;
    removeEventListener('scroll', offer);
    showInvite();
  };
  if (!seen && !location.hash) setTimeout(() => { addEventListener('scroll', offer, { passive: true }); offer(); }, 3000);
}
