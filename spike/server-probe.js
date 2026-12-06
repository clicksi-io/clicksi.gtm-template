// GT0 live check: server (sGTM) template probe.
// Paste into a new TAG template's Code tab in the SERVER container (Templates > Tag templates > New).
// Fields to add (Text unless noted): endpoint, bearer, keyId, useHmac (Checkbox)
// Permissions: the editor detects them from the require() calls; set their values as listed in docs/gt0-spike.md.
// Nothing here is the real template: it only logs what each sandbox API does.

const log = require('logToConsole');
const getAllEventData = require('getAllEventData');
const getEventData = require('getEventData');
const getCookieValues = require('getCookieValues');
const getRequestHeader = require('getRequestHeader');
const getRemoteAddress = require('getRemoteAddress');
const getClientName = require('getClientName');
const sendHttpRequest = require('sendHttpRequest');
const sha256Sync = require('sha256Sync');
const hmacSha256 = require('hmacSha256');
const JSON = require('JSON');

log('GT0 client', getClientName());
log('GT0 event data', JSON.stringify(getAllEventData()));
log('GT0 order',
  'transaction_id', getEventData('transaction_id'),
  'value', getEventData('value'),
  'currency', getEventData('currency'),
  'coupon', getEventData('coupon'),
  'items', JSON.stringify(getEventData('items')));
log('GT0 consent x-ga-gcs', getEventData('x-ga-gcs'));
log('GT0 cookie clicksi_attr', getCookieValues('clicksi_attr'));
log('GT0 ua header', getRequestHeader('user-agent'), 'ua event', getEventData('user_agent'));
log('GT0 xff', getRequestHeader('x-forwarded-for'), 'remote', getRemoteAddress(), 'ip_override', getEventData('ip_override'));

// Expected: ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad
log('GT0 sha256Sync("abc") hex', sha256Sync('abc', { outputEncoding: 'hex' }));

const fixedBody = '{"order_id":"T-1","amount":"10.00","currency":"EUR"}';
const headers = { 'Content-Type': 'application/json' };
if (data.useHmac) {
  const signature = hmacSha256(fixedBody, data.keyId, { outputEncoding: 'base64' });
  log('GT0 hmacSha256 base64', signature);
  headers['X-Webhook-Signature'] = signature;
}
if (data.bearer) headers.Authorization = 'Bearer ' + data.bearer;

sendHttpRequest(data.endpoint, { method: 'POST', headers: headers, timeout: 5000 }, fixedBody)
  .then((response) => {
    log('GT0 response', response.statusCode, response.body);
    data.gtmOnSuccess();
  }, (error) => {
    log('GT0 request failed', error.reason);
    data.gtmOnFailure();
  });
