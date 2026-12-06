___INFO___

{
  "type": "TAG",
  "id": "cvt_temp_public_id",
  "version": 1,
  "securityGroups": [],
  "displayName": "GT0 probe",
  "brand": {"id": "brand_dummy", "displayName": ""},
  "description": "GT0 spike probe: logs what each sandbox API does. Not the real template.",
  "containerContexts": ["WEB"]
}


___TEMPLATE_PARAMETERS___

[
  {"type": "SELECT", "name": "mode", "displayName": "Mode", "macrosInSelect": false, "selectItems": [{"value": "capture", "displayValue": "capture"}, {"value": "purchase", "displayValue": "purchase"}], "simpleValueType": true},
  {"type": "TEXT", "name": "endpoint", "displayName": "Endpoint", "simpleValueType": true},
  {"type": "TEXT", "name": "publishableKey", "displayName": "Publishable key", "simpleValueType": true},
  {"type": "TEXT", "name": "orderId", "displayName": "Order id", "simpleValueType": true},
  {"type": "TEXT", "name": "value", "displayName": "Value", "simpleValueType": true},
  {"type": "TEXT", "name": "currency", "displayName": "Currency", "simpleValueType": true},
  {"type": "TEXT", "name": "padLength", "displayName": "Pad length", "simpleValueType": true}
]


___SANDBOXED_JS_FOR_WEB_TEMPLATE___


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


___WEB_PERMISSIONS___

[
  {"instance": {"key": {"publicId": "logging", "versionId": "1"}, "param": [{"key": "environments", "value": {"type": 1, "string": "all"}}]}, "clientAnnotations": {"isEditedByUser": true}, "isRequired": true},
  {"instance": {"key": {"publicId": "get_url", "versionId": "1"}, "param": [{"key": "urlParts", "value": {"type": 1, "string": "any"}}, {"key": "queriesAllowed", "value": {"type": 1, "string": "any"}}]}, "clientAnnotations": {"isEditedByUser": true}, "isRequired": true},
  {"instance": {"key": {"publicId": "set_cookies", "versionId": "1"}, "param": [{"key": "allowedCookies", "value": {"type": 2, "listItem": [{"type": 3, "mapKey": [{"type": 1, "string": "name"}, {"type": 1, "string": "domain"}, {"type": 1, "string": "path"}, {"type": 1, "string": "secure"}, {"type": 1, "string": "session"}], "mapValue": [{"type": 1, "string": "clicksi_attr"}, {"type": 1, "string": "*"}, {"type": 1, "string": "*"}, {"type": 1, "string": "any"}, {"type": 1, "string": "any"}]}]}}]}, "clientAnnotations": {"isEditedByUser": true}, "isRequired": true},
  {"instance": {"key": {"publicId": "get_cookies", "versionId": "1"}, "param": [{"key": "cookieAccess", "value": {"type": 1, "string": "specific"}}, {"key": "cookieNames", "value": {"type": 2, "listItem": [{"type": 1, "string": "clicksi_attr"}]}}]}, "clientAnnotations": {"isEditedByUser": true}, "isRequired": true},
  {"instance": {"key": {"publicId": "access_consent", "versionId": "1"}, "param": [{"key": "consentTypes", "value": {"type": 2, "listItem": [{"type": 3, "mapKey": [{"type": 1, "string": "consentType"}, {"type": 1, "string": "read"}, {"type": 1, "string": "write"}], "mapValue": [{"type": 1, "string": "ad_storage"}, {"type": 8, "boolean": true}, {"type": 8, "boolean": false}]}, {"type": 3, "mapKey": [{"type": 1, "string": "consentType"}, {"type": 1, "string": "read"}, {"type": 1, "string": "write"}], "mapValue": [{"type": 1, "string": "analytics_storage"}, {"type": 8, "boolean": true}, {"type": 8, "boolean": false}]}]}}]}, "clientAnnotations": {"isEditedByUser": true}, "isRequired": true},
  {"instance": {"key": {"publicId": "send_pixel", "versionId": "1"}, "param": [{"key": "allowedUrls", "value": {"type": 1, "string": "specific"}}, {"key": "urls", "value": {"type": 2, "listItem": [{"type": 1, "string": "https://dev-api.clicksi.io/*"}]}}]}, "clientAnnotations": {"isEditedByUser": true}, "isRequired": true}
]


___TESTS___

scenarios:
- name: capture sets the cookie when consent is granted
  code: |-
    mock('getQueryParameters', (key) => key === 'clk_tc' ? 'TC' : (key === 'clk_s' ? 'S' : undefined));
    mock('isConsentGranted', true);
    runCode({mode: 'capture'});
    assertApi('setCookie').wasCalled();
    assertApi('gtmOnSuccess').wasCalled();
- name: capture sets no cookie without consent
  code: |-
    mock('getQueryParameters', (key) => key === 'clk_tc' ? 'TC' : (key === 'clk_s' ? 'S' : undefined));
    mock('isConsentGranted', false);
    runCode({mode: 'capture'});
    assertApi('setCookie').wasNotCalled();


___NOTES___

GT0 spike probe (clicksi.gtm-template, spike/web-probe.js).
