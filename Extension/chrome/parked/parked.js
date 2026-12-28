// A page of Snow Squirrel for Chrome's own for a tab that a tab suspender held whose address downloads a file instead of
// opening a page (src/worker.js, runMigration). Opening the address only downloads the file again, so the tab can't
// leave the suspender's page by itself; this page takes it over, with the title and address in its link
// (#title=…&url=…), so the suspender can be removed without closing the tab and losing the address.
import { makeElement } from '../popup/render.js';
import * as W from '../src/logic/words.js';
import { followLook } from '../src/look-page.js';

followLook();

const q = new URLSearchParams(location.hash.slice(1));
const title = q.get('title') || W.PARKED_UNTITLED;
const url = q.get('url') || '';
document.title = title;

async function closeTab() {
  const tab = await chrome.tabs.getCurrent();
  if (tab) chrome.tabs.remove(tab.id);
}

document.getElementById('page').append(
  makeElement('img', { class: 'logo', src: '../icons/icon128.png', alt: '' }),
  makeElement('h1', { id: 'title', text: title }),
  makeElement('p', { class: 'lede', text: W.PARKED_WHY }),
  makeElement('section', { class: 'card' },
    makeElement('p', { class: 'note', text: W.PARKED_ADDRESS }),
    makeElement('p', { class: 'address' }, makeElement('a', { href: url, text: url })),
    makeElement('div', { class: 'row' },
      makeElement('a', { class: 'btn primary', href: url, text: W.PARKED_DOWNLOAD }),
      makeElement('button', { class: 'btn', onclick: closeTab }, W.PARKED_CLOSE))),
);
