// Opened once, when the extension is installed. The all-sites permission is asked here, with the cost of saying
// no, and never assumed (decided 21 November 2026: "an optional host permission for all sites, asked at setup
// with the cost of saying no"). Laid out to fit one laptop screen: how to use it across the top, the two choices
// side by side below, each stacking into one column in a narrow window.
import { makeElement } from '../popup/render.js';
import { icon } from '../popup/icons.js';
import * as W from '../src/logic/words.js';
import { followLook } from '../src/look-page.js';

followLook();

const page = document.getElementById('page');
page.classList.add('welcome');
const ALL_SITES = { origins: ['<all_urls>'] };

// The answer, in a box with a check (or a warning when Chrome said no) in place of the buttons, so it's plain that the
// click worked; then what's next. The notes about Chrome's question and the cost of Not now go, since it's answered.
function showAnswer(title, text, ok) {
  const box = makeElement('div', { class: ok ? 'confirm' : 'confirm off', role: 'status' },
    icon(ok ? 'check' : 'warn'),
    makeElement('div', {}, makeElement('b', { text: `${title}.` }), makeElement('span', { text: ` ${text}` })));
  document.getElementById('asking')?.remove();
  for (const n of document.querySelectorAll('.before-answer')) n.remove();
  const actions = document.getElementById('actions');
  actions.replaceWith(makeElement('div', { id: 'actions' }, box,
    makeElement('p', { class: 'note', text: `${W.SETUP_CLOSE} ${W.SETUP_NEXT}` })));
}

async function answer(yes) {
  let granted = false;
  if (yes) {
    // while Chrome's own question is open, the buttons wait and say where to look
    for (const b of document.querySelectorAll('#actions button')) b.disabled = true;
    const primary = document.querySelector('#actions .primary');
    primary.textContent = W.SETUP_ASKING;
    document.getElementById('actions').after(makeElement('p', { class: 'note', id: 'asking', text: W.SETUP_ASKING_NOTE }));
    granted = await chrome.permissions.request(ALL_SITES).catch(() => false);
  }
  await chrome.runtime.sendMessage({ type: 'act', action: 'sites', on: granted }).catch(() => {});
  if (!yes) showAnswer(W.SETUP_DONE_NO_TITLE, W.SETUP_DONE_NO, true);
  else if (granted) showAnswer(W.SETUP_DONE_YES_TITLE, W.SETUP_DONE_YES, true);
  else showAnswer(W.SETUP_REFUSED_TITLE, W.SETUP_REFUSED.replace("Chrome did not allow it, so this", 'So this'), false);
}

// Optional, after the one choice: let it turn off extensions you don't need, with what stays on said up front.
async function allowExtensions(btn) {
  btn.disabled = true;
  await chrome.runtime.sendMessage({ type: 'act', action: 'restEnabled', on: true }).catch(() => {});
  const ok = await chrome.permissions.request({ permissions: ['management'] }).catch(() => false);
  const row = document.getElementById('ext-actions');
  row.replaceWith(makeElement('div', { id: 'ext-actions', class: ok ? 'confirm' : 'confirm off', role: 'status' },
    icon(ok ? 'check' : 'warn'), makeElement('div', { text: ok ? W.SETUP_EXT_DONE : W.PAUSE_REFUSED })));
  document.getElementById('ext-note')?.remove();
  if (!ok) await chrome.runtime.sendMessage({ type: 'act', action: 'restEnabled', on: false }).catch(() => {});
}

// The Mac app's step only on a Mac, where Snow Squirrel runs.
const onMac = await chrome.runtime.getPlatformInfo().then((p) => p.os === 'mac').catch(() => false);
const steps = onMac ? [...W.SETUP_STEPS, [...W.SETUP_STEP_MAC, W.SETUP_OPTIONAL]] : W.SETUP_STEPS;

page.append(
  makeElement('header', { class: 'top' },
    makeElement('img', { class: 'logo', src: '../icons/icon128.png', alt: '' }),
    makeElement('div', {},
      makeElement('h1', { id: 'title', text: W.SETUP_TITLE }),
      makeElement('p', { class: 'lede strong', text: W.SETUP_LEDE }))),
  // how to use it first, so the page that opens after installing reads as a welcome, not a warning
  makeElement('section', { class: 'card how', 'aria-labelledby': 'how' },
    makeElement('h2', { id: 'how', text: W.SETUP_HOW }),
    makeElement('ol', { class: 'step-row' }, ...steps.map(([title, text, optional], i) => makeElement('li', {},
      makeElement('h3', {}, makeElement('span', { class: 'step-n', text: W.setupStep(i + 1) }), ` ${title}`,
        optional ? makeElement('span', { class: 'optional', text: ` (${optional})` }) : null),
      makeElement('p', { text })))),
    makeElement('p', { class: 'note', text: W.SETUP_NOTHING_ELSE })),
  makeElement('div', { class: 'choices' },
    makeElement('section', { class: 'card', 'aria-labelledby': 'ask' },
      makeElement('h2', { id: 'ask', text: W.SETUP_ASK }),
      makeElement('p', { text: W.SETUP_WHY }),
      makeElement('div', { class: 'row', id: 'actions' },
        makeElement('button', { class: 'btn primary', onclick: () => answer(true) }, W.SETUP_YES),
        makeElement('button', { class: 'btn tall', onclick: () => answer(false) }, W.SETUP_NO)),
      makeElement('p', { class: 'note before-answer', text: W.SITES_HOW }),
      makeElement('p', { class: 'note before-answer', text: W.SETUP_NO_COST })),
    makeElement('section', { class: 'card', 'aria-labelledby': 'ext' },
      makeElement('div', { class: 'head' }, makeElement('h2', { id: 'ext', text: W.EXT_REC_TITLE }), makeElement('span', { class: 'tag', text: W.SETUP_OPTIONAL_TAG })),
      makeElement('p', { text: W.SETUP_EXT_LINE }),
      makeElement('div', { class: 'row', id: 'ext-actions' },
        makeElement('button', { class: 'btn tall', onclick: (e) => allowExtensions(e.currentTarget) }, W.EXT_REC_ALLOW)),
      makeElement('p', { class: 'note', id: 'ext-note', text: W.SETUP_EXT_NOTE }))),
);

chrome.permissions.contains(ALL_SITES).then((granted) => { if (granted) showAnswer(W.SETUP_DONE_YES_TITLE, W.SETUP_DONE_YES, true); });
