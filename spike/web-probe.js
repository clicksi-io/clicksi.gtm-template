// GT0 live check: web (client) template probe.
// Paste into a new TAG template's Code tab (Tag Manager > Templates > Tag templates > New).
// Fields to add on the Fields tab (all Text unless noted):
//   mode (Drop-down: capture | purchase), endpoint, publishableKey, orderId, value, currency, padLength
// Permissions: the editor detects them from the require() calls; set their values as listed in docs/gt0-spike.md.
// Nothing here is the real template: it only logs what each sandbox API does.

const log = require('logToConsole');
const getUrl = require('getUrl');
const getQueryParameters = require('getQueryParameters');
const setCookie = require('setCookie');
const getCookieValues = require('getCookieValues');
const isConsentGranted = require('isConsentGranted');
const addConsentListener = require('addConsentListener');
const sendPixel = require('sendPixel');
const encodeUriComponent = require('encodeUriComponent');
const getTimestampMillis = require('getTimestampMillis');
const JSON = require('JSON');

const COOKIE = 'clicksi_attr';
const THIRTY_DAYS = 2592000;

log('GT0 url', getUrl());

const tc = getQueryParameters('clk_tc');
const s = getQueryParameters('clk_s');
const coupon = getQueryParameters('coupon');
log('GT0 codes', tc, s, coupon);

const adStorage = isConsentGranted('ad_storage');
const analyticsStorage = isConsentGranted('analytics_storage');
log('GT0 consent', 'ad_storage', adStorage, 'analytics_storage', analyticsStorage);
addConsentListener('ad_storage', (type, granted) => log('GT0 consent changed', type, granted));

if (data.mode === 'capture') {
  if (tc && s && adStorage && analyticsStorage) {
    const value = JSON.stringify({ tc: tc, s: s, cp: coupon, t: getTimestampMillis() });
    setCookie(COOKIE, value, {
      domain: 'auto',
      path: '/',
      'max-age': THIRTY_DAYS,
      secure: true,
      samesite: 'Lax'
    }, true);
    log('GT0 cookie set, length', value.length);
  }
  log('GT0 cookie now', getCookieValues(COOKIE));
  data.gtmOnSuccess();
} else {
  const stored = getCookieValues(COOKIE)[0];
  const attr = stored ? JSON.parse(stored) : undefined;
  const codeTc = tc || (attr ? attr.tc : undefined);
  const codeS = s || (attr ? attr.s : undefined);

  let pad = '';
  const padLength = data.padLength ? data.padLength * 1 : 0;
  for (let i = 0; i < padLength; i++) pad += 'x';

  const url = data.endpoint +
    '?k=' + encodeUriComponent(data.publishableKey || '') +
    '&oid=' + encodeUriComponent(data.orderId || '') +
    '&v=' + encodeUriComponent(data.value || '') +
    '&cur=' + encodeUriComponent(data.currency || '') +
    '&tc=' + encodeUriComponent(codeTc || '') +
    '&s=' + encodeUriComponent(codeS || '') +
    '&cp=' + encodeUriComponent(coupon || (attr ? attr.cp || '' : '')) +
    (pad ? '&pad=' + pad : '');
  log('GT0 pixel url length', url.length);

  // A non-image response (404 / 204) fires onFailure; the request itself still went out (see DevTools > Network).
  sendPixel(url, () => {
    log('GT0 pixel onSuccess');
    data.gtmOnSuccess();
  }, () => {
    log('GT0 pixel onFailure');
    data.gtmOnSuccess();
  });
}
