// Draws the popup from a view (src/logic/view.js) and the popup's own state (ui). No chrome.* calls, so
// dev/preview.html draws the same popup from made-up data. Tab titles come from web pages, so they only ever
// go in as text (textContent), never as markup.
import * as W from '../src/logic/words.js';
import { icon, flake, REASON_ICON } from './icons.js';
import { drawToolbarIcon } from '../src/logic/toolbar-icon.js';

export function makeElement(tag, props = {}, ...kids) {
  const el = document.createElement(tag);
  for (const [k, v] of Object.entries(props)) {
    if (v == null || v === false) continue;
    if (k === 'class') el.className = v;
    else if (k === 'text') el.textContent = v;
    // Through the style object, which the popup's content security policy allows, unlike a style attribute.
    else if (k === 'style') el.style.cssText = v;
    else if (k.startsWith('on')) el.addEventListener(k.slice(2).toLowerCase(), v);
    else if (k === 'checked' || k === 'value' || k === 'disabled') el[k] = v;
    else el.setAttribute(k, v === true ? '' : v);
  }
  for (const kid of kids.flat()) if (kid != null && kid !== false) el.append(kid);
  return el;
}

function faviconBox(row) {
  if (row.favicon) {
    const box = makeElement('span', { class: 'fav img', 'aria-hidden': 'true' });
    const img = makeElement('img', { src: row.favicon, alt: '' });
    img.addEventListener('error', () => {
      box.className = 'fav';
      box.style.background = row.color;
      box.textContent = row.letter;
    });
    box.append(img);
    return box;
  }
  const tile = makeElement('span', { class: 'fav', 'aria-hidden': 'true', text: row.letter });
  tile.style.background = row.color;
  return tile;
}

// ---------- the top band ----------

function band(view, ui, on) {
  const b = view.band;
  // How Snow Squirrel for Chrome works with Snow Squirrel, as an icon in the corner: its words on hover and to screen readers,
  // and a click opens Settings, whose first card says it in full. No icon where there is no Snow Squirrel to work with.
  const corner = b.link ? makeElement('button', {
    class: `iconbtn corner link${b.link.state === 'linked' ? '' : ' off'}`, title: b.link.text, 'aria-label': b.link.text, 'data-key': 'link',
    onclick: (e) => { e.stopPropagation(); on.showSettings(); },
  }, icon(b.link.state === 'linked' ? 'sync' : 'syncOff')) : null;
  // With a tool open (Saved, Always on, Settings, or Suggestions), a pill under the title says what waits elsewhere,
  // and the whole band goes back home on a click, as in Snow Squirrel. Suggestions waiting: the pill opens them.
  const toolOpen = ['protected', 'windows', 'settings', 'suggestions'].includes(ui.screen);
  const waiting = ui.screen === 'suggestions' ? 0 : view.suggestions.count;
  const pill = toolOpen ? makeElement('button', { class: `pill tone-${b.tone}`, 'data-key': 'home',
    onclick: (e) => { e.stopPropagation(); if (waiting) on.openSuggestions(); else on.home(); } },
    icon('chevLeft'), W.backLabel({ suggestions: waiting, session: Boolean(view.session) })) : null;
  return makeElement('header', { class: `band tone-${b.tone}${toolOpen ? ' goes-home' : ''}`, onclick: toolOpen ? on.home : null }, corner,
    // Not a live region itself: it is redrawn often, and a fresh live region is not reliably read. popup.js says a
    // change in memory through the one lasting live region instead.
    makeElement('div', { class: 'status' }, flake(b.melting),
      makeElement('div', {}, makeElement('h1', { text: b.title }), makeElement('p', { text: b.line }), pill)));
}

// ---------- home ----------

function notice(view, on) {
  const n = view.notice;
  if (!n) return null;
  const box = makeElement('div', {}, makeElement('p', { class: 'lede strong', text: n.text }));
  if (n.link) {
    box.append(makeElement('button', { class: 'btn quiet', style: 'margin:4px 0 0 -6px', 'aria-label': n.link.aria, 'data-key': 'get', onclick: on.getCoolHead },
      n.link.label, icon('external')));
  }
  return box;
}

function questions(view, on) {
  return view.questions.map((q) => makeElement('section', { class: 'card', 'aria-labelledby': `q${q.key}` },
    makeElement('div', { class: 'head' }, makeElement('h2', { id: `q${q.key}`, text: q.title })),
    makeElement('p', { text: q.line }),
    makeElement('div', { class: 'row' },
      ...q.options.map((o) => makeElement('button', { class: 'btn tall', 'aria-label': `${W.KEEP_THIS}: ${o.label}`, 'data-key': `q${q.key}-${o.tabId}`, onclick: () => on.keepAnswer(q.key, o.tabId) }, o.label)),
      makeElement('button', { class: 'btn tall', 'data-key': `q${q.key}-none`, onclick: () => on.keepAnswer(q.key, null) }, W.KEEP_NEITHER))));
}


// ---------- option cues ----------

// What a card's main option does about the problem, as Snow Squirrel's options show it: a small label in capitals with
// an icon, in the text color, since the status colors never mean "click here". Only on the cards' main buttons: the
// tab rows' Keep, Sleep, and Close stay as they are.
const IMPACT_ICON = { [W.IMPACT_HELPS]: 'helps', [W.IMPACT_LATER]: 'later' };
function impactTag(words) {
  return makeElement('span', { class: 'impact' }, icon(IMPACT_ICON[words] || 'helps'), makeElement('span', { text: words }));
}

// The recommended option's line, under a thin rule: "Snow Squirrel for Chrome recommends this", with the reason where
// the facts give one. Tied to the button by aria-describedby, so it is heard with it.
function recommendedLine(view, id) {
  const r = view.recommended;
  return r?.id === id && r.why ? makeElement('p', { class: 'recline', id: `rec-${id}`, text: r.why }) : null;
}
function recommendedProps(view, id) {
  const rec = view.recommended?.id === id;
  return { rec, describedBy: rec && view.recommended.why ? `rec-${id}` : null };
}

function sessionCard(view, ui, on) {
  const s = view.session;
  const rows = s.tabs.map((t) => makeElement('li', { class: 'tab slim' }, faviconBox(t), makeElement('div', { class: 'tabmain' }, makeElement('span', { class: 'tabtitle', title: t.title, text: t.title }))));
  const card = makeElement('section', { class: 'card session', 'aria-labelledby': 'ses-h' },
    makeElement('div', { class: 'head' }, makeElement('h2', { id: 'ses-h', text: s.title })),
    // how a session works, above its tabs, so it is read before the list
    ui.ending ? null : makeElement('p', { class: 'note', style: 'margin-top:4px', text: s.note }),
    makeElement('ul', { class: 'tabs', style: 'margin-top:6px', 'aria-label': 'Tabs in this session' }, rows));
  if (!ui.ending) {
    card.append(makeElement('div', { class: 'row' }, makeElement('button', { class: 'btn tall', 'data-key': 'end', onclick: on.endSession }, W.END_SESSION)));
  } else {
    const input = makeElement('input', { type: 'text', value: ui.groupName ?? s.defaultName, 'data-key': 'group-name', oninput: (e) => on.groupName(e.target.value) });
    card.append(makeElement('div', { class: 'divider' },
      makeElement('h2', { id: 'save-h', text: s.saveQuestion }),
      makeElement('p', { style: 'margin:4px 0 0', text: W.SAVE_WHY }),
      makeElement('label', { class: 'field' }, W.GROUP_NAME, input),
      makeElement('div', { class: 'row' },
        makeElement('button', { class: 'btn primary', 'data-key': 'save', onclick: () => on.save(input.value) }, W.SAVE),
        makeElement('button', { class: 'btn tall', 'data-key': 'end-without', onclick: on.endWithout }, W.END_WITHOUT)),
      makeElement('p', { class: 'note', text: s.endNote })));
  }
  return card;
}

function heldRow(row, ui, on) {
  const confirming = ui.confirm && ui.confirm.tabId === row.id ? ui.confirm.action : null;
  const warnId = `warn-${row.id}`;
  const acts = makeElement('span', { class: 'acts', role: 'group', 'aria-label': row.title });
  // Keep is hidden on a pinned tab: pinned tabs stay loaded already, so it would add nothing.
  if (!row.pinned) {
    acts.append(makeElement('button', {
      class: row.kept ? 'btn pressed' : 'btn',
      'aria-pressed': row.kept ? 'true' : 'false',
      'aria-label': `${row.kept ? W.KEPT : W.KEEP}: ${row.title}`,
      title: row.kept ? W.KEPT_TIP : W.KEEP_TIP,
      'data-key': `keep-${row.id}`,
      onclick: () => on.keep(row.id, !row.kept),
    }, row.kept ? icon('check') : null, row.kept ? W.KEPT : W.KEEP));
  }
  // Chrome can't put the tab in front of you to sleep, so Sleep isn't offered there.
  if (!row.active) {
    acts.append(makeElement('button', {
      class: 'btn', 'aria-label': `${W.SLEEP}: ${row.title}`, 'data-key': `sleep-${row.id}`,
      'aria-describedby': confirming === 'sleep' ? warnId : null, onclick: () => on.sleep(row),
    }, W.SLEEP));
  }
  acts.append(makeElement('button', {
    class: 'btn danger', 'aria-label': `${W.CLOSE}: ${row.title}`, 'data-key': `close-${row.id}`,
    'aria-describedby': confirming === 'close' ? warnId : null, onclick: () => on.close(row),
  }, W.CLOSE));
  const main = makeElement('div', { class: 'tabmain' },
    // the title is the button that brings the tab forward, in its own window, so it can be checked before keeping,
    // sleeping, or closing it; an arrow says it goes somewhere
    makeElement('button', { class: 'tabtitle show', title: `${W.SHOW}: ${row.title}`, 'aria-label': `${W.SHOW}: ${row.title}`,
      'data-key': `show-${row.id}`, onclick: () => on.show(row.id) },
      makeElement('span', { class: 'name', text: row.title }), icon('external')),
    makeElement('div', { class: 'tabline' }, makeElement('span', { class: 'reason' }, icon(REASON_ICON[row.reason]), row.reasonText), acts));
  if (confirming) {
    main.append(makeElement('div', { class: 'warn', id: warnId }, icon('warn'), makeElement('span', { text: W.warning(confirming, row.risk) })));
  }
  return makeElement('li', { class: 'tab' }, faviconBox(row), main);
}

// Always on, opened from the bottom bar as Trusted is in Snow Squirrel: what stays on, in two parts. Tabs: the tabs that
// stay awake and why. Extensions: the ones that stay on when extensions pause (once pausing is on and allowed).
function protectedScreen(view, ui, on) {
  const tabs = makeElement('section', { class: 'part', 'aria-labelledby': 'p-tabs' },
    makeElement('h3', { class: 'parthead', id: 'p-tabs' }, W.PROTECTED_TABS, makeElement('span', { class: 'count', text: view.held.countText })));
  if (view.held.tabs.length === 0) tabs.append(makeElement('p', { class: 'lede', text: W.PROTECTED_EMPTY }));
  else {
    tabs.append(makeElement('p', { class: 'lede', text: W.PROTECTED_LEDE }),
      makeElement('ul', { class: 'tabs', 'aria-labelledby': 'p-tabs' }, view.held.tabs.map((r) => heldRow(r, ui, on))));
  }
  const main = makeElement('main', { class: 'middle', 'aria-label': W.PROTECTED }, screenTitle(W.PROTECTED, on), tabs, sitesPart(view, on), extensionsPart(view, ui, on));
  return [band(view, ui, on), main, toolbar(view, ui, on)];
}

// Sites whose every tab stays awake: the list, each with Remove, and the site you're on, to add it.
function sitesPart(view, on) {
  const sites = view.sites || { list: [], add: null };
  const part = makeElement('section', { class: 'part', 'aria-labelledby': 'p-sites' },
    makeElement('h3', { class: 'parthead', id: 'p-sites' }, W.SITES_PART, makeElement('span', { class: 'count', text: String(sites.list.length) })),
    makeElement('p', { class: 'lede', text: sites.list.length ? W.SITES_LEDE : W.SITES_NONE }));
  if (sites.list.length) {
    part.append(makeElement('ul', { class: 'sitelist', 'aria-labelledby': 'p-sites' }, sites.list.map((host) => makeElement('li', { class: 'ext' },
      makeElement('span', { class: 'tabmain' }, makeElement('span', { class: 'tabtitle', text: host })),
      makeElement('button', { class: 'btn', 'data-key': `site-${host}`, 'aria-label': `${W.SITE_REMOVE}: ${host}`, onclick: () => on.keepSite(host, false) }, W.SITE_REMOVE)))));
  }
  if (sites.add) {
    part.append(makeElement('div', { class: 'row' }, makeElement('button', { class: 'btn', 'data-key': 'site-add', onclick: () => on.keepSite(sites.add, true) }, icon('globe'), W.siteAdd(sites.add))));
  }
  return part;
}

// The design drew two columns; a 360 px popup has room for one, so the two lists stack, each named. The switch that
// pauses extensions heads them, since it decides what the lists mean.
function extensionsPart(view, ui, on) {
  const st = view.settings;
  const cols = ui.safe;
  const part = makeElement('section', { class: 'part', id: 'p-ext-part', 'aria-labelledby': 'p-ext' },
    makeElement('h3', { class: 'parthead', id: 'p-ext' }, W.SAFE_TITLE),
    makeElement('label', { class: 'choice' },
      makeElement('input', { type: 'checkbox', checked: st.restEnabled, 'data-key': 'rest-on', onchange: (e) => on.restEnabled(e.target.checked) }),
      makeElement('span', {}, makeElement('b', { text: W.REST_TOGGLE }), makeElement('span', { class: 'why', text: W.REST_WHY }))));
  if (!st.restEnabled) return part;
  if (st.restingText) part.append(makeElement('p', { class: 'note', text: st.restingText }));
  if (!st.managementGranted) {
    part.append(makeElement('p', { class: 'note', text: W.REST_NEEDS }),
      makeElement('div', { class: 'row' }, makeElement('button', { class: 'btn primary', 'data-key': 'allow', onclick: on.openSafe }, W.PAUSE_ALLOW)));
  } else if (!cols || (cols.alwaysOn.length === 0 && cols.rest.length === 0)) {
    part.append(makeElement('p', { class: 'note', text: W.SAFE_EMPTY }));
  } else {
    part.append(
      makeElement('section', { 'aria-labelledby': 'on-h' }, makeElement('p', { class: 'sub', id: 'on-h', text: `${W.SAFE_ON} · ${cols.alwaysOn.length}` }),
        makeElement('ul', { class: 'tabs' }, cols.alwaysOn.map((e) => extensionRow(e, false, on)))),
      makeElement('section', { 'aria-labelledby': 'rest-h2' }, makeElement('p', { class: 'sub', id: 'rest-h2', text: `${W.SAFE_REST} · ${cols.rest.length}` }),
        makeElement('ul', { class: 'tabs' }, cols.rest.map((e) => extensionRow(e, true, on)))));
  }
  return part;
}

// The toolbar icon's styles, each drawn at all three levels to pick one by sight, as Snow Squirrel's Settings do
// (SettingsView.swift, IconStylePicker): the badge by its shapes and colors, the melting snowflake by its drawing alone,
// and the blue tile, Chrome's alone, by the badge's shapes and colors with more contrast.
function iconCard(st, on) {
  // dark when the page's own text is light, so the drawings match the card they sit on
  const rgb = (getComputedStyle(document.body).color.match(/\d+(\.\d+)?/g) || ['0', '0', '0']).map(Number);
  const dark = (0.2126 * rgb[0] + 0.7152 * rgb[1] + 0.0722 * rgb[2]) / 255 > 0.5;
  const stylePicture = (style, level) => {
    const c = makeElement('canvas', { width: '44', height: '44', class: 'iconpic', 'aria-hidden': 'true' });
    drawToolbarIcon(c.getContext('2d'), 44, level, dark, style);
    return c;
  };
  return makeElement('section', { class: 'card', 'aria-labelledby': 'icon-h' },
    makeElement('h2', { id: 'icon-h', text: W.ICON_TITLE }),
    makeElement('div', { class: 'iconhead', 'aria-hidden': 'true' }, makeElement('span', {}), ...W.ICON_LEVELS.map((t) => makeElement('span', { text: t }))),
    makeElement('div', { role: 'radiogroup', 'aria-labelledby': 'icon-h' }, W.ICON_STYLES.map(([style, name, how]) => {
      const pressed = st.iconStyle === style;
      // the drawings are hidden from screen readers, so the row's name says what each one shows: in the name, not a
      // description, which VoiceOver treats as a hint and skips when hints are off
      return makeElement('button', { class: pressed ? 'iconrow on' : 'iconrow', role: 'radio', 'aria-checked': pressed ? 'true' : 'false',
        'aria-label': `${name}. ${how}. ${W.iconLooksSpoken(style)}`, 'data-key': `icon-${style}`, onclick: () => on.iconStyle(style) },
        makeElement('span', { class: 'iconname' }, makeElement('b', { text: name }), makeElement('span', { class: 'why', text: how })),
        stylePicture(style, 'good'), stylePicture(style, 'warning'), stylePicture(style, 'issue'));
    })));
}

// Recommends letting Snow Squirrel for Chrome turn off unneeded extensions, saying what stays on, until allowed or set
// aside; Settings keeps the switch either way.
function extensionsTipCard(view, on) {
  if (!view.extRec) return null;
  const { rec, describedBy } = recommendedProps(view, 'extrec');
  return makeElement('section', { class: 'card', 'aria-labelledby': 'extrec-h' },
    makeElement('div', { class: 'head' }, makeElement('h2', { id: 'extrec-h', text: W.EXT_REC_TITLE }), impactTag(W.IMPACT_LATER)),
    makeElement('p', { text: W.EXT_REC_LINE }),
    makeElement('p', { class: 'note', text: W.EXT_REC_NOTE }),
    makeElement('div', { class: 'row' },
      makeElement('button', { class: rec ? 'btn primary' : 'btn tonal', 'data-key': 'extrec-allow', 'aria-describedby': describedBy, onclick: on.extRecAllow }, W.EXT_REC_ALLOW),
      makeElement('button', { class: 'btn tall', 'data-key': 'extrec-later', onclick: on.extRecLater }, W.EXT_REC_LATER)),
    recommendedLine(view, 'extrec'));
}

// Each page open more than once, its title showing a copy that would close, so they can be checked first. After
// closing, what closed shows for a few seconds, then the card goes and the next option turns blue (view.js,
// duplicatesResult). If Chrome closed none, the card stays, its button there to try again, with a line saying so; once the
// copies are gone (closed by hand, say), so is the card. Neither result is a live region: the popup says what happened
// through its one lasting live region (popup.js), and a region rebuilt on each redraw would be read again and again.
function duplicatesCard(view, on) {
  const c = view.closedDups;
  if (c && !c.failed) {
    return makeElement('section', { class: 'card', 'aria-labelledby': 'dup-h' },
      makeElement('div', { class: 'head' }, makeElement('h2', { id: 'dup-h' }, icon('check'), W.closedDuplicatesTitle(c.n))),
      makeElement('ul', { class: 'duplist' }, c.groups.map((x) => makeElement('li', {}, makeElement('span', { class: 'name', text: x.title }),
        x.n > 1 ? makeElement('span', { class: 'why', text: ` × ${x.n}` }) : null))),
      makeElement('p', { class: 'note', text: W.CLOSED_DUPS_NOTE }));
  }
  const d = view.duplicates;
  if (!d) return null;
  const { rec, describedBy } = recommendedProps(view, 'dups');
  return makeElement('section', { class: 'card', 'aria-labelledby': 'dup-h' },
    // its tag only where closing frees memory now: a copy that's asleep frees nothing
    makeElement('div', { class: 'head' }, makeElement('h2', { id: 'dup-h', text: d.title }), view.dupsFrees ? impactTag(W.IMPACT_HELPS) : null),
    c?.failed ? makeElement('p', { class: 'failed' }, icon('warn'), makeElement('span', { text: W.DUPS_FAILED_LINE })) : null,
    makeElement('p', { text: d.line }),
    makeElement('ul', { class: 'duplist' }, (d.items || []).map((x) => makeElement('li', {},
      makeElement('button', { class: 'tabtitle show', title: `${W.SHOW}: ${x.title}`, 'aria-label': `${W.SHOW}: ${x.title}`,
        'data-key': `dup-show-${x.showId}`, onclick: () => on.show(x.showId) }, makeElement('span', { class: 'name', text: x.title }), icon('external')),
      makeElement('span', { class: 'why', text: W.extraCopies(x.extra) })))),
    makeElement('div', { class: 'row' }, makeElement('button', { class: rec ? 'btn primary' : 'btn tonal', 'data-key': 'dups', 'aria-describedby': describedBy, onclick: on.closeDuplicates }, d.button)),
    recommendedLine(view, 'dups'));
}

// Tabs whose page loaded days ago, each with how long, to reload: a page open for days uses more memory than a fresh
// one. Tabs with typing not sent, a call, or sound never show here (view.js, reloadable).
function reloadCard(view, on) {
  const d = view.reload;
  if (!d) return null;
  const { rec, describedBy } = recommendedProps(view, 'reload');
  return makeElement('section', { class: 'card', 'aria-labelledby': 'reload-h' },
    makeElement('div', { class: 'head' }, makeElement('h2', { id: 'reload-h', text: d.title }), impactTag(W.IMPACT_HELPS)),
    makeElement('p', { text: d.line }),
    makeElement('ul', { class: 'duplist' }, d.items.map((x) => makeElement('li', {},
      makeElement('button', { class: 'tabtitle show', title: `${W.SHOW}: ${x.title}`, 'aria-label': `${W.SHOW}: ${x.title}`,
        'data-key': `reload-show-${x.id}`, onclick: () => on.show(x.id) }, makeElement('span', { class: 'name', text: x.title }), icon('external')),
      makeElement('span', { class: 'why', text: x.why })))),
    makeElement('p', { class: 'note', text: d.note }),
    makeElement('div', { class: 'row' }, makeElement('button', { class: rec ? 'btn primary' : 'btn tonal', 'data-key': 'reload', 'aria-describedby': describedBy, onclick: on.reloadOld }, d.button)),
    recommendedLine(view, 'reload'));
}

// Gmail's Chat, for people who do not use it. Only Gmail can turn it off, so the button opens Gmail's settings, and the
// steps say where to go; I use Chat sets the card aside for good.
function chatCard(view, on) {
  const c = view.gmailChat;
  if (!c) return null;
  return makeElement('section', { class: 'card', 'aria-labelledby': 'chat-h' },
    makeElement('div', { class: 'head' }, makeElement('h2', { id: 'chat-h', text: c.title }), impactTag(W.IMPACT_HELPS)),
    makeElement('p', { text: c.line }),
    makeElement('p', { class: 'note', text: W.CHAT_STEPS }),
    makeElement('div', { class: 'row' },
      makeElement('button', { class: 'btn tonal', 'data-key': 'chat-open', onclick: on.chatOpen }, W.CHAT_OPEN, icon('external')),
      makeElement('button', { class: 'btn tall', 'data-key': 'chat-keep', onclick: on.chatKeep }, W.CHAT_KEEP)));
}

// ---------- the bottom bar ----------

// As in Snow Squirrel's own bottom bar: each tool is an icon over its name, and the open one is white on Cool blue.
// Tools is home. Effort sits above the tools, always in view, since it can change with the task at hand.
function toolbar(view, ui, on) {
  const l = view.levels;
  const tool = (key, ico, label, open, props) => makeElement('button', { class: `tool${open ? ' open' : ''}`, 'data-key': key, 'aria-current': open ? 'page' : null, ...props },
    makeElement('span', { class: 'toolicon' }, icon(ico)), makeElement('span', { class: 'toolname', text: label }));
  const badge = (t, n) => { if (n) t.querySelector('.toolicon').append(makeElement('span', { class: 'badge', 'aria-hidden': 'true', text: String(n) })); return t; };
  const saved = view.windows?.saved.length || 0;
  return makeElement('footer', { class: `bottom tone-${l.tone}` },
    effortBar(view, on),
    makeElement('nav', { class: 'tools', 'aria-label': W.NAME },
      tool('tools', 'tools', W.TOOLS, ui.screen === 'home', { onclick: on.home }),
      badge(tool('windows', 'windowSaved', W.WINDOWS_SHORT, ui.screen === 'windows', { 'aria-label': `${W.WINDOWS}, ${saved}`, onclick: on.openWindows }), saved),
      badge(tool('protected', 'shield', W.PROTECTED, ui.screen === 'protected', { 'aria-label': `${W.PROTECTED}, ${view.held.countText}`, onclick: on.openProtected }), view.held.count),
      tool('settings', 'gear', W.SETTINGS, ui.screen === 'settings', { onclick: on.openSettings })));
}

// Effort: Auto apart, with a faint fill of its own and a stronger divider; then Light, Balanced, and Focus, each with
// one, two, or three thin pills for how many tabs it puts to sleep. A click sets the level at once. The line under the
// bar says what the chosen level does; a level under the pointer or keyboard focus shows its own line there instead,
// in italics, until focus leaves or the pointer leaves the bar, when it falls back to the other if it's still on a
// level, else to the chosen level's line. The pointer leaving one level isn't enough: the gap
// and divider after Auto, and the pills' rounded ends, belong to no level, so crossing them would show the chosen
// level's line for a moment between two others; the last level the pointer was over keeps the line until it reaches
// another or leaves the bar. Arrow keys move between levels without choosing; Enter or Space
// chooses, so moving along with the keyboard doesn't change the level on the way.
function effortBar(view, on) {
  const l = view.levels;
  const enabled = l.options.filter((o) => !o.disabled);
  const chosen = l.options.find((o) => o.id === l.chosen);
  const steps = ['light', 'balanced', 'focus'];
  // the chosen level's line, or what it is doing now when that is more than its line says (view.js: a session
  // pausing it, or Auto waiting for Snow Squirrel)
  // a level and what it does; Auto, waiting for Snow Squirrel, says only what it needs
  const optionLine = (o) => (o.disabled && l.needs ? [l.needs] : [makeElement('b', { text: `${o.label}: ` }), o.bar]);
  const currentLine = () => (l.status ? [l.status] : chosen ? optionLine(chosen) : []);
  const line = makeElement('p', { class: 'effline', id: 'eff-line' }, ...currentLine());
  // Every line this bar can show, hidden, in the same place as the one shown, so the space under the bar is always
  // the tallest of them: a line that takes two rows (Auto waiting for Snow Squirrel, a session pausing the level) doesn't
  // push the bar up under a still pointer, which would move the pointer onto another level and back, over and over.
  const room = [makeElement('p', { class: 'effline room', 'aria-hidden': 'true' }, ...currentLine()),
    ...l.options.filter((o) => o.id !== l.chosen).map((o) => makeElement('p', { class: 'effline room preview', 'aria-hidden': 'true' }, ...optionLine(o)))];
  // the level under the pointer and the one with keyboard focus, kept apart, so one going falls back to the other
  let over = null;
  let focused = null;
  const show = (o) => {
    const other = Boolean(o) && o.id !== l.chosen;
    line.classList.toggle('preview', other);
    line.replaceChildren(...(other ? optionLine(o) : currentLine()));
  };
  const keydown = pillKeys(enabled.map((o) => o.id));
  // one tab stop in the group: the chosen level, even one waiting for Snow Squirrel, or the first that can be chosen
  const chosenShown = l.options.some((o) => o.id === l.chosen);
  const buttons = l.options.map((o) => {
    const on_ = o.id === l.chosen;
    const k = steps.indexOf(o.id) + 1;
    return makeElement('button', {
      class: `${o.id === 'auto' ? 'auto' : 'step'}${on_ ? ' on' : ''}`,
      role: 'radio', 'aria-checked': on_ ? 'true' : 'false', tabindex: on_ || (!chosenShown && o === enabled[0]) ? '0' : '-1',
      'aria-disabled': o.disabled ? 'true' : null, title: o.disabled && l.needs ? l.needs : o.what,
      'data-choice': o.id, 'data-key': `level-${o.id}`,
      onclick: () => { if (!o.disabled) on.level(o.id); }, onkeydown: keydown,
      onmouseenter: () => { over = o; show(o); }, onfocus: () => { focused = o; show(o); }, onblur: () => { focused = null; show(over); },
    },
    o.id === 'auto' ? icon('sparkle') : null,
    makeElement('span', { text: o.label }),
    k ? makeElement('span', { class: 'pips', 'aria-hidden': 'true' }, ...Array.from({ length: k }, () => makeElement('i'))) : null);
  });
  return makeElement('div', { class: 'effortbar' },
    makeElement('span', { class: 'efflabel', id: 'eff-label', text: W.LEVEL_LABEL }),
    makeElement('div', { class: `choices${l.options.length === 3 ? ' three' : ''}`, role: 'radiogroup', 'aria-labelledby': 'eff-label', 'aria-describedby': 'eff-line', onmouseleave: () => { over = null; show(focused); } }, buttons),
    makeElement('div', { class: 'efflines' }, line, ...room));
}

// The pill's keys, for Effort and Appearance alike: arrow keys, Home, and End move between the choices that can be
// chosen without choosing; Enter or Space chooses, as a button does. From a choice not in the list (Auto waiting for
// Snow Squirrel), right goes to the first and left to the last.
function pillKeys(ids) {
  return (e) => {
    const at = ids.indexOf(e.currentTarget.dataset.choice);
    const i = at < 0 ? (e.key === 'ArrowLeft' || e.key === 'ArrowUp' ? 0 : -1) : at;
    let next = null;
    if (e.key === 'ArrowRight' || e.key === 'ArrowDown') next = ids[(i + 1) % ids.length];
    if (e.key === 'ArrowLeft' || e.key === 'ArrowUp') next = ids[(i - 1 + ids.length) % ids.length];
    if (e.key === 'Home') next = ids[0];
    if (e.key === 'End') next = ids[ids.length - 1];
    if (next) {
      e.preventDefault();
      e.currentTarget.parentElement.querySelector(`[data-choice="${next}"]`)?.focus();
    }
  };
}

// Appearance: System, Light, or Dark in the same pill as Effort, the chosen one in Cool blue; System, which follows
// Chrome, set apart as Effort's Auto is, with a half-dark circle, and Light and Dark with a sun and a moon. One tab stop,
// the chosen one, and the arrow keys between them.
function lookPill(st, on) {
  const keydown = pillKeys(W.LOOK_CHOICES.map(([look]) => look));
  return makeElement('div', { class: 'choices even', role: 'radiogroup', 'aria-labelledby': 'look-h', 'aria-describedby': 'look-line', style: 'margin-top:8px' },
    W.LOOK_CHOICES.map(([look, name]) => {
      const chosen = st.look === look;
      return makeElement('button', {
        class: `${look === 'system' ? 'auto' : 'step'}${chosen ? ' on' : ''}`, role: 'radio', 'aria-checked': chosen ? 'true' : 'false', tabindex: chosen ? '0' : '-1',
        'data-choice': look, 'data-key': `look-${look}`, onclick: () => on.look(look), onkeydown: keydown,
      }, icon(look === 'system' ? 'system' : look === 'light' ? 'sun' : 'moon'), makeElement('span', { text: name }));
    }));
}

// ---------- saved windows ----------

// Each saved window with Reopen and Remove, both asking first in the row itself; then anything in the parent folder
// Snow Squirrel didn't put there, with Tidy, which moves it out and never deletes it. Saving a window is on Tools.
// The save dialog, over Tools: opened by Tools' Save this window row or its shortcut, with a few words to name the
// folder, the whole name shown as it will be, and Save and close. Null while it is closed.
function saveDialog(view, ui, on) {
  if (!ui.saveDialog) return null;
  const w = view.windows;
  const words = (ui.windowWords ?? '').trim();
  const name = W.windowFolderName(words || w.defaultWords, w.tabsHere, w.day);
  // Save and close pressed: the field holds still, and the button's place says what is happening
  const busy = ui.windowSaving === 'saving' || ui.windowSaving === 'saved';
  const savedNow = ui.windowSaving === 'saved' && ui.windowSaved;
  // the X cancels until Save and close is pressed; after, it only closes the dialog
  const closeName = ui.windowSaving === 'saving' ? W.CLOSE_DIALOG_SAVING : savedNow ? W.CLOSE_DIALOG_DONE : W.CLOSE_DIALOG;
  const input = makeElement('input', { type: 'text', maxlength: '40', value: ui.windowWords ?? '', placeholder: W.WINDOWS_DESCRIBE_HINT, readonly: busy, 'aria-describedby': 'win-as',
    'data-key': 'window-words', oninput: (e) => on.windowWords(e.target.value),
    onkeydown: (e) => { if (e.key === 'Enter' && !e.isComposing) on.saveWindow(e.target.value); } });
  const risky = ui.windowRisky && w.risky.length;
  // A click outside the dialog closes it, only when it both starts and ends there, so a selection dragged out of
  // the field doesn't.
  let pressedOutside = false;
  return makeElement('div', { class: 'veil',
    onpointerdown: (e) => { pressedOutside = e.target === e.currentTarget; },
    onclick: (e) => { if (pressedOutside && e.target === e.currentTarget) on.closeDialog(); pressedOutside = false; } },
    makeElement('section', { class: 'dialog', role: 'dialog', 'aria-modal': 'true', 'aria-labelledby': 'win-dlg-h', 'aria-describedby': 'win-dlg-p' },
      makeElement('div', { class: 'screenhead' }, makeElement('h2', { id: 'win-dlg-h', text: W.SAVE_DIALOG_TITLE }),
        makeElement('button', { class: 'iconbtn', 'aria-label': closeName, title: closeName, 'data-key': 'close-dialog', onclick: on.closeDialog }, icon('x'))),
      makeElement('p', { class: 'lede', id: 'win-dlg-p', text: W.SAVE_DIALOG_LEDE }),
      makeElement('label', { class: 'field' }, W.WINDOWS_DESCRIBE, input),
      // The field's description, read when the field gets focus; not a live region, which a screen reader would speak
      // on every key. While saving, the popup says what happens itself.
      makeElement('p', { class: 'savedas', id: 'win-as', text: savedNow ? W.windowsSavedAs(ui.windowSaved.name || name) : W.windowsWillSaveAs(name) }),
      risky ? makeElement('div', { class: 'warn', id: 'win-risky' }, icon('warn'), makeElement('span', { text: W.windowsRisky(w.risky) })) : null,
      // why the last Save didn't close the window; already said aloud, so not a live region itself
      ui.windowSaid ? makeElement('div', { class: 'warn', id: 'win-said', 'data-key': 'window-said' }, icon('warn'), makeElement('span', { text: ui.windowSaid })) : null,
      // While saving, a bar and the count in Save and close's place, at its height, so nothing in the dialog moves;
      // once saved, a tick and what was saved, just before the window closes. Said aloud by the popup, so not a live
      // region itself; focus waits here, since the button is gone.
      // The focused part names itself (focus lands here): a group named by the words.
      busy ? makeElement('div', { class: 'saving', tabindex: '-1', 'data-key': 'window-saving', role: 'group', 'aria-labelledby': 'win-saving-t' },
        // named by the words beside it (not a live region; the popup says them aloud once); no bar once saved, so the
        // saved result has one voice
        savedNow ? null : makeElement('progress', { role: 'progressbar', 'aria-labelledby': 'win-saving-t' }),
        makeElement('p', {}, savedNow ? icon('check') : null, makeElement('span', { id: 'win-saving-t', text: savedNow ? ui.windowSaved.said : W.windowsSaving(w.tabsHere) })))
        : makeElement('button', { class: 'btn primary wide', 'data-key': 'window-save', 'aria-describedby': risky ? 'win-risky' : ui.windowSaid ? 'win-said' : null,
          onclick: () => on.saveWindow(input.value) }, risky ? W.WINDOWS_SAVE_ANYWAY : W.WINDOWS_SAVE),
      makeElement('p', { class: 'note', text: w.granted ? W.WINDOWS_SAVE_NOTE : `${W.WINDOWS_SAVE_NOTE} ${W.WINDOWS_ASKS}` })));
}

function windowsScreen(view, ui, on) {
  const w = view.windows;
  const saved = makeElement('section', { class: 'part', 'aria-labelledby': 'win-list-h' },
    makeElement('h3', { class: 'parthead', id: 'win-list-h' }, W.WINDOWS_SAVED, makeElement('span', { class: 'count', text: String(w.saved.length) })));
  if (!w.saved.length) saved.append(makeElement('p', { class: 'lede', text: W.WINDOWS_EMPTY }));
  else saved.append(makeElement('ul', { class: 'sitelist', 'aria-labelledby': 'win-list-h' }, w.saved.map((f) => savedRow(f, ui, on))));
  const others = w.others.length ? makeElement('section', { class: 'part', 'aria-labelledby': 'win-others-h' },
    makeElement('h3', { class: 'parthead', id: 'win-others-h' }, W.WINDOWS_OTHERS, makeElement('span', { class: 'count', text: String(w.others.length) })),
    makeElement('p', { class: 'lede', text: W.WINDOWS_OTHERS_WHY }),
    makeElement('ul', { class: 'sitelist' }, w.others.map((o) => makeElement('li', { class: 'ext' }, makeElement('span', { class: 'tabmain' }, makeElement('span', { class: 'tabtitle', title: o.title, text: o.title }))))),
    makeElement('div', { class: 'row' }, makeElement('button', { class: 'btn', 'data-key': 'win-tidy', onclick: on.tidyWindows }, W.WINDOWS_TIDY))) : null;
  const main = makeElement('main', { class: 'middle', 'aria-label': W.WINDOWS }, screenTitle(W.WINDOWS, on), saved, others);
  return [band(view, ui, on), main, toolbar(view, ui, on)];
}

// A saved window: its words, with its count and age under them, Reopen, and a small bin to remove it. Either asks in
// the row itself: the line under the words says what will happen, and the row's buttons become the answer and Cancel,
// so the list keeps its shape and nothing opens below it.
function savedRow(f, ui, on) {
  const asking = ui.confirmWindow?.id === f.id ? ui.confirmWindow.action : null;
  const reopen = asking === 'reopen';
  const line = asking ? (reopen ? W.windowsReopenAsk(f.n) : W.windowsRemoveAsk(f.n)) : W.windowsLine(f.n, f.ago);
  const acts = asking
    ? [makeElement('button', { class: reopen ? 'btn primary' : 'btn danger solid', 'data-key': `win-yes-${f.id}`, onclick: () => (reopen ? on.reopenWindow(f.id) : on.removeWindow(f.id)) },
        reopen ? W.WINDOWS_REOPEN : W.WINDOWS_DELETE),
      makeElement('button', { class: 'btn', 'data-key': `win-no-${f.id}`, onclick: () => on.askWindow(null) }, W.WINDOWS_CANCEL)]
    : [makeElement('button', { class: 'btn', 'data-key': `win-reopen-${f.id}`, 'aria-label': `${W.WINDOWS_REOPEN}: ${f.name}`, onclick: () => on.askWindow(f.id, 'reopen') }, W.WINDOWS_REOPEN),
      makeElement('button', { class: 'iconbtn bin', 'data-key': `win-remove-${f.id}`, 'aria-label': `${W.WINDOWS_REMOVE}: ${f.name}`, title: W.WINDOWS_REMOVE, onclick: () => on.askWindow(f.id, 'remove') }, icon('trash'))];
  // the folder's own words as the title; its count and age on the line under, so the title isn't cut short by them
  return makeElement('li', { class: `ext savedwin${asking ? ` asking ${asking}` : ''}`, role: asking ? 'group' : null, 'aria-label': asking ? f.name : null },
    makeElement('span', { class: 'tabmain' }, makeElement('span', { class: 'tabtitle', title: f.name, text: f.words }),
      makeElement('span', { class: 'why', 'aria-live': 'polite', text: line })),
    makeElement('span', { class: 'acts' }, ...acts));
}

function home(view, ui, on) {
  // a session's Save form is the one blue button while it shows, so no card is recommended then
  if (ui.ending && view.recommended) view = { ...view, recommended: null };
  const main = makeElement('main', { class: 'middle', 'aria-label': W.NAME },
    ui.laterNote ? makeElement('p', { class: 'note laternote', role: 'status', text: W.MIGRATE_LATER_NOTE }) : null,
    view.offline ? makeElement('section', { class: 'card', 'aria-labelledby': 'off-h' },
      makeElement('h2', { id: 'off-h', text: view.offline.title }),
      makeElement('p', { text: view.offline.line }),
      makeElement('div', { class: 'row' }, makeElement('button', { class: 'btn', 'data-key': 'offline-settings', onclick: on.openSettings }, view.offline.button))) : null,
    notice(view, on),
    // above the tools when there are any, since they are what to look at first; with none there is no row, and the tools are where they were
    suggestionsRow(view, on),
    toolsList(view, ui, on),
    toolResultLine(ui, on),
    view.session ? sessionCard(view, ui, on) : null);
  const parts = [band(view, ui, on), main, toolbar(view, ui, on)];
  const dialog = saveDialog(view, ui, on);
  // While the dialog is open, everything under it is out of reach of the keyboard and screen readers.
  if (dialog) for (const p of parts) p.inert = true;
  return [...parts, dialog];
}

// The tools, a row each with what it does. Sleep tab and Sleep others act at once; Merge and Session open more
// first, so each has a chevron: Merge's points down to its choice, which opens in the list directly under Merge and
// pushes Session down; Session's points right, to its own screen. Session's
// name is blue when nothing else is recommended, as Start a session's button was; during a session it shows as on,
// and a press brings the session's card into view.
function toolsList(view, ui, on) {
  const rec = view.recommended?.id === 'start' && !view.session;
  const row = (key, [name, why], props, extra = '', chev = null) => makeElement('button', { class: `lrow${extra}`, 'data-key': key, ...props },
    makeElement('span', { class: 'lico' }, icon({ 'sleep-tab': 'moon', 'sleep-others': 'moonTabs', merge: 'merge', start: 'play', 'save-window': 'windowSaved' }[key])),
    makeElement('span', { class: 'lmain' }, makeElement('span', { class: 'lname', text: name }), makeElement('span', { class: 'lwhy', text: why })),
    chev ? icon(chev, 'ico lchev') : null);
  return makeElement('div', { class: 'lcard', role: 'group', 'aria-label': W.TOOLS },
    row('sleep-tab', W.TOOL.sleepTab, { onclick: on.sleepTab }),
    row('sleep-others', W.TOOL.sleepOthers, { onclick: on.sleepOthers }),
    row('merge', W.TOOL.merge, { 'aria-expanded': ui.merge ? 'true' : 'false', 'aria-controls': ui.merge ? 'merge-card' : null, onclick: on.mergeOpen }, ui.merge ? ' on' : '', ui.merge ? 'chevUp' : 'chevDown'),
    ui.merge ? mergeCard(view, on) : null,
    view.session
      ? row('start', [W.TOOL.session[0], W.TOOL_SESSION_ON], { onclick: on.showSession }, ' on', 'chevDown')
      : row('start', W.TOOL.session, { onclick: on.openStart }, rec ? ' rec' : '', 'chevRight'),
    // Opens the save dialog over Tools. Saved windows lists what it saved.
    row('save-window', W.TOOL.saveWindow, { 'aria-haspopup': 'dialog', onclick: on.saveDialog }, '', 'chevRight'));
}

// What a tool just did, with Undo where it can be undone. Not a live region itself: popup.js says it aloud through
// the one lasting live region, as it does every result.
function toolResultLine(ui, on) {
  const d = ui.done;
  if (!d) return null;
  return makeElement('p', { class: 'toolsaid' }, makeElement('span', { text: d.text }),
    d.undo ? makeElement('button', { class: 'linkbtn', 'data-key': 'undo', onclick: on.undo }, W.UNDO) : null);
}

// Merge, opened: the other windows, each by its front tab and how many tabs it has, with Merge here; Cancel closes it.
// It sits in the tools list, directly under the Merge row (the .lcard's own divider lines frame it).
function mergeCard(view, on) {
  const others = view.merge?.others || [];
  return makeElement('div', { class: 'card mergepanel', id: 'merge-card', role: 'group', 'aria-labelledby': 'mg-h' },
    makeElement('div', { class: 'head' }, makeElement('h2', { id: 'mg-h', text: W.MERGE_TITLE })),
    makeElement('p', { text: others.length ? W.MERGE_LINE : W.MERGE_NONE }),
    others.length ? makeElement('ul', { class: 'sitelist' }, others.map((o) => makeElement('li', { class: 'ext' },
      makeElement('span', { class: 'tabmain' }, makeElement('span', { class: 'tabtitle', title: o.title, text: o.title }), makeElement('span', { class: 'why', text: W.mergeRow(o.n) })),
      makeElement('span', { class: 'acts' }, makeElement('button', { class: 'btn', 'data-key': `merge-${o.id}`, 'aria-label': `${W.MERGE_HERE}: ${o.title}`, onclick: () => on.merge(o.id) }, W.MERGE_HERE))))) : null,
    makeElement('div', { class: 'row' }, makeElement('button', { class: 'btn tall', 'data-key': 'merge-cancel', onclick: on.mergeOpen }, W.MERGE_CANCEL)));
}

// The width the thin scroll bar takes where bars take room (0 where they overlay the content, as on a Mac with a
// trackpad), as --sbw on the page. The middle reserves that width on both sides (popup.css) so it never changes width
// when its scroll bar comes and goes, and its side padding gives the same back, so the margins stay 16 px each.
export function measureScrollbar(doc) {
  // Without a page to measure on (the tests' stand-in page), --sbw stays unset and the margins are the plain 16 px.
  if (!doc.body?.append) return;
  const probe = doc.createElement('div');
  probe.style.cssText = 'position:absolute;visibility:hidden;width:60px;height:60px;overflow:scroll;scrollbar-width:thin';
  doc.body.append(probe);
  const w = probe.offsetWidth - probe.clientWidth;
  probe.remove();
  doc.documentElement.style.setProperty('--sbw', `${Math.max(0, w) || 0}px`);
}

// Merge has just opened: scroll the middle so the choice can be seen without scrolling. When the Merge row and its
// panel fit in the middle, the panel's foot is brought to the foot of the middle (as little as it takes); when they
// do not (a long list of windows), the Merge row goes to the top, so the panel's heading and the first windows
// show and the rest is a scroll away, with the fade at the foot saying so. Scrolls up only as far as the row.
export function showMerge(root) {
  const main = root.querySelector('main');
  const row = root.querySelector('[data-key="merge"]');
  const card = root.querySelector('#merge-card');
  if (!main?.getBoundingClientRect || !row || !card) return;
  const m = main.getBoundingClientRect();
  const r = row.getBoundingClientRect();
  const c = card.getBoundingClientRect();
  const below = parseFloat(getComputedStyle(main).paddingBottom) || 0;
  const fits = c.bottom - r.top <= main.clientHeight - below;
  const down = c.bottom + below - m.bottom;
  main.scrollTop += fits ? (down > 0 ? down : Math.min(0, r.top - m.top)) : r.top - m.top;
}

// The suggestions, counted once, with the recommended one named; it opens the page with their cards. None: no row.
function suggestionsRow(view, on) {
  const s = view.suggestions;
  if (!s.count) return null;
  return makeElement('button', { class: 'sugrow', 'data-key': 'suggestions', onclick: on.openSuggestions },
    makeElement('span', { class: 'sugn', 'aria-hidden': 'true', text: String(s.count) }),
    makeElement('span', { class: 'lmain' }, makeElement('span', { class: 'lname', text: W.suggestions(s.count) }),
      s.recommended ? makeElement('span', { class: 'lwhy', text: W.recommendedLabel(s.recommended) }) : null),
    icon('chevRight', 'ico lchev'));
}

// Suggestions: the cards that were on home, the recommended one blue.
function suggestionsScreen(view, ui, on) {
  const main = makeElement('main', { class: 'middle', 'aria-label': W.SUGGESTIONS }, screenTitle(W.SUGGESTIONS, on),
    questions(view, on), duplicatesCard(view, on), reloadCard(view, on), chatCard(view, on), extensionsTipCard(view, on),
    // while a Close duplicates result shows, its card is there, so the page is not empty
    view.suggestions.count || view.closedDups ? null : makeElement('p', { class: 'lede', text: W.SUGGESTIONS_NONE }));
  return [band(view, ui, on), main, toolbar(view, ui, on)];
}

// ---------- start a session ----------

function pick(row, ticked, on) {
  return makeElement('label', { class: 'pick' },
    makeElement('input', { type: 'checkbox', checked: ticked, 'data-key': `pick-${row.id}`, onchange: (e) => on.tick(row.id, e.target.checked) }),
    makeElement('span', { class: 'box', 'aria-hidden': 'true' }, icon('check')),
    faviconBox(row),
    makeElement('span', { class: 'tabmain' }, makeElement('span', { class: 'tabtitle', title: row.title, text: row.title }), makeElement('span', { class: 'why', text: row.why })));
}

const OTHERS_SHOWN = 4;

export function startCounts(start, ticked) {
  const unticked = start.rows.filter((r) => !ticked.has(r.id));
  const sleep = unticked.filter((r) => r.ifUnticked === 'sleep').length;
  const stayLoaded = unticked.filter((r) => r.ifUnticked !== 'sleep' && r.ifUnticked !== 'none').map((r) => ({ id: r.id, reason: r.ifUnticked }));
  return { sleep, stayLoaded, ticked: start.rows.filter((r) => ticked.has(r.id)).length };
}

function startScreen(view, ui, on) {
  const st = ui.start;
  const byId = new Map(st.rows.map((r) => [r.id, r]));
  const suggested = st.suggested.map((id) => byId.get(id));
  const others = st.others.map((id) => byId.get(id));
  const shown = ui.showAllOthers ? others : others.slice(0, OTHERS_SHOWN);
  const counts = startCounts(st, ui.ticked);
  const main = makeElement('main', { class: 'middle', 'aria-label': W.START },
    makeElement('div', { class: 'screenhead' }, makeElement('h2', { text: W.START }),
      makeElement('button', { class: 'iconbtn', 'aria-label': W.CLOSE_START, title: W.CLOSE_START, 'data-key': 'close-start', onclick: on.closeStart }, icon('x'))),
    makeElement('p', { class: 'lede', text: W.START_LEDE }),
    makeElement('label', { class: 'pick framed' },
      makeElement('input', { type: 'checkbox', checked: ui.windowOnly, 'data-key': 'window-only', onchange: (e) => on.windowOnly(e.target.checked) }),
      makeElement('span', { class: 'box', 'aria-hidden': 'true' }, icon('check')),
      makeElement('span', { class: 'tabmain' }, makeElement('span', { style: 'display:block;font-weight:600', text: W.WINDOW_ONLY }), makeElement('span', { class: 'why', text: W.windowOnlyWhy(st.windowTabs) }))),
    suggested.length ? makeElement('div', {},
      makeElement('p', { class: 'sub', id: 'sug', text: `${W.SUGGESTED} · ${suggested.length}` }),
      makeElement('div', { role: 'group', 'aria-labelledby': 'sug' }, suggested.map((r) => pick(r, ui.ticked.has(r.id), on)))) : null,
    others.length ? makeElement('div', {},
      makeElement('p', { class: 'sub', id: 'oth', text: `${W.OTHERS} · ${others.length}` }),
      makeElement('div', { role: 'group', 'aria-labelledby': 'oth' }, shown.map((r) => pick(r, ui.ticked.has(r.id), on))),
      others.length > OTHERS_SHOWN ? makeElement('button', { class: 'more', 'aria-expanded': ui.showAllOthers ? 'true' : 'false', 'data-key': 'more', onclick: on.showMore },
        icon(ui.showAllOthers ? 'chevDown' : 'chevRight'), ui.showAllOthers ? W.SHOW_FEWER : W.showMore(others.length - OTHERS_SHOWN)) : null) : null);
  const footer = makeElement('footer', { class: 'pinned' },
    makeElement('button', { class: 'btn primary wide', disabled: counts.ticked === 0, 'aria-describedby': 'start-note', 'data-key': 'start-go', onclick: on.startSession }, W.startButton(counts.ticked)),
    makeElement('p', { class: 'note', id: 'start-note', text: W.startNote(counts.sleep, counts.stayLoaded, st.resting) }));
  return [band(view, ui, on), main, footer];
}

// ---------- settings ----------

// A tool's title: a back arrow before its name, which goes back a level, home; an X is kept for cancelling a task, as
// Start a session and the save dialog do. The pill in the band, the band, and the tool again go back home too.
function screenTitle(title, on) {
  return makeElement('div', { class: 'screenhead' },
    makeElement('button', { class: 'iconbtn back', 'aria-label': W.BACK, title: W.BACK, 'data-key': 'tool-back', onclick: on.home }, icon('back')),
    makeElement('h2', { text: title }));
}

function radio(name, value, checked, title, why, onchange) {
  return makeElement('label', { class: 'choice' },
    makeElement('input', { type: 'radio', name, value: String(value), checked, 'data-key': `${name}-${value}`, onchange }),
    makeElement('span', {}, makeElement('b', { text: title }), why ? makeElement('span', { class: 'why', text: why }) : null));
}

function settingsScreen(view, ui, on) {
  const st = view.settings;
  const link = view.band.link;
  const main = makeElement('main', { class: 'middle', 'aria-label': W.SETTINGS },
    screenTitle(W.SETTINGS, on),
    // what the corner icon in the band stands for, in full
    link ? makeElement('section', { class: 'card', id: 'coolhead-card', 'aria-labelledby': 'ch-h' },
      makeElement('h2', { id: 'ch-h', text: W.COOL_HEAD_TITLE }),
      makeElement('p', { class: `linkline${link.state === 'linked' ? '' : ' off'}` }, icon(link.state === 'linked' ? 'sync' : 'syncOff'), makeElement('b', { text: link.text })),
      makeElement('p', { class: 'why', text: link.state === 'linked' ? W.COOL_HEAD_LINE : link.state === 'notRunning' ? W.NOTICE_NOT_RUNNING : `${W.NOTICE_NOT_LINKED} ${W.NOTICE_HAVE_IT}` })) : null,
    // while tabs are moving, how far along, with no button to start another move
    view.migrate?.running ? makeElement('section', { class: 'card', 'aria-labelledby': 'mig-h' },
      makeElement('h2', { id: 'mig-h', text: W.MIGRATE_SETTINGS }),
      makeElement('p', { class: 'strong', text: W.migrateRunning(view.migrate.done, view.migrate.total) }),
      makeElement('progress', { style: 'width:100%', max: String(view.migrate.total || 1), value: String(view.migrate.done), 'aria-label': W.migrateProgress(view.migrate.done, view.migrate.total) }),
      makeElement('p', { class: 'note', text: W.MIGRATE_KEEP_GOING }))
    : view.migrate?.count ? makeElement('section', { class: 'card', 'aria-labelledby': 'mig-h' },
      makeElement('h2', { id: 'mig-h', text: W.MIGRATE_SETTINGS }),
      makeElement('p', { text: W.migrateHeading(view.migrate.count, view.migrate.from) }),
      makeElement('div', { class: 'row' }, makeElement('button', { class: 'btn', 'data-key': 'open-migrate', onclick: on.openMigrate }, W.MIGRATE_TITLE))) : null,
    makeElement('section', { class: 'card', 'aria-labelledby': 'leave-h' },
      makeElement('h2', { id: 'leave-h', text: W.LEAVE_TITLE }),
      makeElement('div', { role: 'radiogroup', 'aria-labelledby': 'leave-h', style: 'margin-top:6px' },
        radio('leave', 30000, st.leaveDelayMs === 30000, W.LEAVE_30, W.LEAVE_30_WHY, () => on.leaveDelay(30000)),
        radio('leave', 0, st.leaveDelayMs === 0, W.LEAVE_0, W.LEAVE_0_WHY, () => on.leaveDelay(0))),
      makeElement('p', { class: 'note', text: W.LEAVE_NOTE }),
      // a quick look at a sleeping tab puts it back to sleep, so looking for something doesn't wake everything
      makeElement('label', { class: 'choice', style: 'margin-top:8px' },
        makeElement('input', { type: 'checkbox', checked: st.glanceSleep, 'data-key': 'glance', onchange: (e) => on.glanceSleep(e.target.checked) }),
        makeElement('span', {}, makeElement('b', { text: W.GLANCE_TITLE }), makeElement('span', { class: 'why', text: W.GLANCE_WHY })))),
    // set and forget: what keeps tabs with typing or on a call awake, which needs Chrome's access to every site
    makeElement('section', { class: 'card', 'aria-labelledby': 'sites-h' },
      makeElement('h2', { id: 'sites-h', text: W.SITES_TITLE }),
      makeElement('label', { class: 'choice' },
        makeElement('input', { type: 'checkbox', checked: st.sitesGranted, 'data-key': 'sites', onchange: (e) => on.sites(e.target.checked) }),
        makeElement('span', {}, makeElement('b', { text: W.SITES_TOGGLE }), makeElement('span', { class: 'why', text: W.SITES_TOGGLE_WHY }))),
      st.sitesGranted ? null : makeElement('p', { class: 'note', text: W.SITES_ASKS })),
    // Light, Dark, or Chrome's own, as on Snow Squirrel's Settings page (SettingsView.swift); for these pages only
    makeElement('section', { class: 'card', 'aria-labelledby': 'look-h' },
      makeElement('h2', { id: 'look-h', text: W.LOOK_TITLE }),
      lookPill(st, on),
      makeElement('p', { class: 'why', id: 'look-line', style: 'margin-top:6px', text: W.LOOK_SYSTEM_LINE })),
    iconCard(st, on),
    makeElement('section', { class: 'card', 'aria-labelledby': 'key-h' },
      makeElement('h2', { id: 'key-h', text: W.SHORTCUT_TITLE }),
      makeElement('dl', { class: 'keys' },
        ...[[W.SHORTCUT_THIS, st.shortcuts.tab], [W.SHORTCUT_OTHERS, st.shortcuts.others], [W.SHORTCUT_WINDOW, st.shortcuts.window]].flatMap(([name, key]) => [
          makeElement('dt', { text: name }), makeElement('dd', {}, key ? makeElement('kbd', { text: key }) : makeElement('span', { class: 'muted', text: W.SHORTCUT_NONE }))])),
      makeElement('p', { class: 'why', text: W.SHORTCUT_WHAT }),
      makeElement('div', { class: 'row' },
        makeElement('button', { class: 'btn', 'data-key': 'shortcut', onclick: on.shortcut }, st.shortcuts.tab || st.shortcuts.others ? W.SHORTCUT_CHANGE : W.SHORTCUT_SET)),
      makeElement('p', { class: 'note', text: W.SHORTCUT_PAGE })),
    makeElement('section', { class: 'card', 'aria-labelledby': 'off-set-h' },
      makeElement('h2', { id: 'off-set-h', text: W.OFFLINE_TITLE }),
      makeElement('label', { class: 'choice' },
        makeElement('input', { type: 'checkbox', checked: st.offlineHold, 'data-key': 'offline', onchange: (e) => on.offlineHold(e.target.checked) }),
        makeElement('span', {}, makeElement('b', { text: W.OFFLINE_TOGGLE }), makeElement('span', { class: 'why', text: W.OFFLINE_WHY })))),
    makeElement('section', { class: 'card', 'aria-labelledby': 'log-h' },
      makeElement('h2', { id: 'log-h', text: W.LOG_TITLE }),
      makeElement('p', { class: 'why', text: W.LOG_LINE }),
      makeElement('div', { class: 'row' }, makeElement('button', { class: 'btn', 'data-key': 'log-open', onclick: on.openLog }, W.LOG_OPEN, icon('external')))),
    makeElement('section', { class: 'card', 'aria-labelledby': 'about-h' },
      makeElement('h2', { id: 'about-h', text: W.ABOUT_TITLE }),
      makeElement('p', { class: 'version', 'data-key': 'version', text: st.version }),
      makeElement('p', { text: st.about })));
  return [band(view, ui, on), main, toolbar(view, ui, on)];
}

function extensionRow(e, toOn, on) {
  return makeElement('li', { class: 'ext' },
    makeElement('span', { class: 'tabmain' }, makeElement('span', { class: 'tabtitle', title: e.name, text: e.name }),
      e.open ? makeElement('span', { class: 'why', text: W.EXT_OPEN })
        : W.EXT_WHY[e.kind] ? makeElement('span', { class: 'why', text: e.kind === 'admin' ? W.SAFE_ADMIN : W.EXT_WHY[e.kind] })
        : e.everySite ? makeElement('span', { class: 'why heavy', text: W.EXT_EVERY_SITE }) : null),
    e.kind === 'admin' ? null : makeElement('button', {
      class: 'btn', 'data-key': `move-${e.id}`, 'aria-label': `${toOn ? W.MOVE_TO_ON : W.MOVE_TO_REST}: ${e.name}`,
      onclick: () => on.safeMove(e.id, toOn),
    }, toOn ? W.MOVE_TO_ON : W.MOVE_TO_REST));
}

// ---------- moving a suspender's tabs ----------

// Shown once when the popup first finds tabs a suspender holds, and from Settings after. Three states: the offer,
// the move under way, and its result, with the suspender's removal offered once its tabs are safe.
function migrateScreen(view, ui, on) {
  const m = view.migrate || { count: 0 };
  const body = [];
  if (m.running) {
    body.push(makeElement('h2', { text: W.migrateProgress(m.done, m.total) }),
      makeElement('progress', { max: String(m.total || 1), value: String(m.done), 'aria-label': W.migrateProgress(m.done, m.total) }),
      makeElement('p', { class: 'note', text: W.MIGRATE_KEEP_GOING }));
  } else if (m.result) {
    body.push(makeElement('h2', { text: W.migrateDone(m.result.moved) }));
    if (m.result.failed) body.push(makeElement('p', { text: W.migrateFailed(m.result.failed) }));
    if (m.result.stuck) body.push(makeElement('p', { text: W.migrateParked(m.result.stuck) }));
    if (m.result.removeId && !m.count) {
      body.push(makeElement('p', { text: W.migrateRemove(m.result.removeName) }),
        makeElement('div', { class: 'row' },
          makeElement('button', { class: 'btn primary', 'data-key': 'mig-remove', onclick: () => on.migrateRemove(m.result.removeId) }, W.MIGRATE_REMOVE),
          makeElement('button', { class: 'btn', 'data-key': 'mig-close', onclick: on.migrateClose }, W.MIGRATE_NOT_NOW)));
    } else {
      body.push(makeElement('div', { class: 'row' }, makeElement('button', { class: 'btn', 'data-key': 'mig-close', onclick: on.migrateClose }, W.CLOSE_TOOL)));
    }
  } else {
    body.push(makeElement('h2', { text: W.migrateHeading(m.count, m.from) }),
      makeElement('p', { text: W.MIGRATE_HOW }),
      makeElement('p', { class: 'warnline', text: W.MIGRATE_WARN }),
      makeElement('div', { class: 'row' },
        makeElement('button', { class: 'btn primary', 'data-key': 'mig-go', onclick: on.migrate }, W.migrateGo(m.count)),
        makeElement('button', { class: 'btn', 'data-key': 'mig-later', onclick: on.migrateLater }, W.MIGRATE_LATER)));
  }
  const main = makeElement('main', { class: 'middle', 'aria-label': W.MIGRATE_TITLE },
    screenTitle(W.MIGRATE_TITLE, { home: m.running || m.result ? on.migrateClose : on.migrateLater }),
    makeElement('section', { class: 'card migrate' }, ...body));
  return [band(view, ui, on), main, toolbar(view, ui, on)];
}

// ---------- the whole popup ----------

export function render(root, view, ui, on) {
  const screens = { home, suggestions: suggestionsScreen, start: startScreen, settings: settingsScreen, protected: protectedScreen, migrate: migrateScreen, windows: windowsScreen };
  const parts = (screens[ui.screen] || home)(view, ui, on);
  // Keep the person's place: the focused control and the scroll position survive a redraw.
  const focusKey = document.activeElement?.dataset?.key;
  const scroll = root.querySelector('main')?.scrollTop ?? 0;
  const sameScreen = root.dataset.screen === ui.screen;
  root.replaceChildren(...parts.filter(Boolean));
  root.dataset.screen = ui.screen;
  const main = root.querySelector('main');
  if (main && sameScreen) main.scrollTop = scroll;
  // A soft fade at the foot of the middle while there is more below, as in render 1c.
  if (main) {
    const fade = () => main.classList.toggle('more-below', main.scrollTop + main.clientHeight < main.scrollHeight - 2);
    fade();
    main.addEventListener('scroll', fade, { passive: true });
  }
  if (focusKey) {
    const again = root.querySelector(`[data-key="${CSS.escape(focusKey)}"]`);
    // The control may be gone (a closed tab's row, an answered question): focus goes to the section it was in,
    // or the first control, never lost to the page.
    const fallback = focusKey.match(/^(keep|sleep|close)-/) ? root.querySelector('[data-key="protected"]')
      : focusKey.match(/^merge-(\d+|cancel)$/) ? root.querySelector('[data-key="merge"]')
      // a result's Undo that went with its result: the first tool, not the suggestions row that is now above the tools
      : focusKey === 'undo' ? root.querySelector('[data-key="sleep-tab"]') : null;
    // Without scrolling: focus() alone brings the control into view, which jumped the list back to the top whenever
    // the focused control was above where the person had scrolled.
    (again || fallback || root.querySelector('main button, main input'))?.focus({ preventScroll: true });
  }
}
