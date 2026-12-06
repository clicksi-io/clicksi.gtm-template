# GT0 spike: Google Tag Manager facts

- **Date:** 2026-12-06
- **Ticket:** GT0 (spike) of the e-commerce integrations epic, Google Tag track
- **Design checked:** the backend's `_implementations_tracking/20261105/ecommerce_integrations/google_tag/grooming.md`
  and the Google Tag questions T1–T7 in `../questions.md`
- **How:** the official docs (links per item), two public Gallery templates as examples of the file format, and the
  Clicksi backend, web and mobile code. Nothing was run in a real GTM container yet; the [live check plan](#live-check-plan)
  lists what still needs one.

Status per fact: **confirmed** (the docs say what the design assumes), **differs** (the docs say something else; the
design changes), **live check** (the docs don't settle it).

## 1. Web (client) template sandbox

Sources: [Custom template APIs](https://developers.google.com/tag-platform/tag-manager/templates/api),
[Custom template permissions](https://developers.google.com/tag-platform/tag-manager/templates/permissions),
[Custom templates quick start](https://developers.google.com/tag-platform/tag-manager/templates) (URL match patterns),
[Consent APIs](https://developers.google.com/tag-platform/tag-manager/templates/consent-apis),
[Consent settings in Tag Manager](https://support.google.com/tagmanager/answer/10718549).

| # | Fact | Status | Effect on the design |
|---|---|---|---|
| 1.1 | **Sending data out.** `sendPixel(url, onSuccess, onFailure)` "makes a GET request"; `injectScript(url, …)` loads a script (GET); `injectHiddenIframe(url, onSuccess)` (GET). No sandbox API takes a request body: there is no `sendHttpRequest`, `fetch` or `sendBeacon` in the web sandbox. | **confirmed**: the web template can't POST JSON through a sandbox API | §2.2 keeps the `GET /integrations/gtm/collect` pixel. The only way to POST would be calling a page global (`navigator.sendBeacon` / `fetch`) through `callInWindow` with the `access_globals` permission. Not recommended: it depends on the page, and a template that executes globals is harder to get through Gallery review. |
| 1.2 | **`sendPixel` callbacks.** The callbacks follow the image load. A response that isn't an image (404, 204, JSON) runs `onFailure`, though the request was sent. | **confirmed** (by how an `<img>` works; the doc only names the callbacks) | `collect` must answer with a real 1×1 GIF and status 200 (already in §2.2), or every success looks like a failure. The tag calls `gtmOnSuccess` in both callbacks. |
| 1.3 | **URL limits for `sendPixel`.** The docs give no length limit. The `send_pixel` permission lists allowed URL patterns; a pattern must be **https** with a host and a path, `*` matches a subdomain or a path of any length, and a URL that matches no pattern makes the call fail. | **confirmed** (patterns); length = **live check** | The template's permission: `https://api.clicksi.io/integrations/gtm/collect*` (plus the DEV / staging hosts only in a dev build, never in the Gallery build). `clk_s` is about 200–300 characters, a signed order token about 100: a few hundred characters in all, far under the 8 KB request line Kestrel allows. The live check sends a long URL anyway. |
| 1.4 | **`setCookie(name, value, options, encode)`.** Options: `domain` (`'auto'` = the broadest domain that works, i.e. the site's registrable domain), `path`, `max-age`, `expires`, `secure`, `samesite`. No `httpOnly` (it's `document.cookie`, so first-party only, readable by page scripts). `encode` (default true) URI-encodes the value. | **confirmed** | `clicksi_attr`: `domain: 'auto'`, `path: '/'`, `max-age: 2592000`, `secure: true`, `samesite: 'Lax'`. Because of `'auto'` the cookie also reaches a first-party sGTM subdomain (see 2.4). A cookie set by JS is capped by Safari at 7 days, and shorter after some link-decorated landings ([WebKit tracking prevention](https://webkit.org/tracking-prevention/)): the design's "30 days" is the request, not a guarantee. Add that to the docs / help text. |
| 1.5 | **`set_cookies` / `get_cookies` permissions.** `set_cookies` is a table of allowed cookie names, each with optional limits on domain, path, `secure` and expiry. `get_cookies` is a list of names. | **confirmed** | Permissions: set + get `clicksi_attr` only. |
| 1.6 | **Reading the URL.** `getUrl(component)` (`protocol`, `host`, `port`, `path`, `query`, `extension`, `fragment`; none = the full URL) and `getQueryParameters(key, retrieveAll)`. The `get_url` permission is per URL part, and query keys are an explicit list (no wildcards). Also `parseUrl(url)`, `getReferrerUrl`, `getReferrerQueryParameters`. | **confirmed** | Permission `get_url`: part `query`, keys `clk_tc`, `clk_s`, `coupon`. |
| 1.7 | **Consent.** `isConsentGranted(type)` (an unset type counts as **granted**), `addConsentListener(type, listener)` (fires on denied ↔ granted), `setDefaultConsentState` / `updateConsentState` (CMP templates only). Permission `access_consent` per type (read / write). Types: `ad_storage`, `analytics_storage`, `ad_user_data`, `ad_personalization`, `functionality_storage`, `personalization_storage`, `security_storage`, plus custom types. Separately, each tag has **Additional consent checks** ("Require additional consent for tag to fire") that the merchant sets on the tag. | **confirmed** | T6 works as designed: no cookie unless `ad_storage` and `analytics_storage` are granted. Two additions: (a) a site with no Consent Mode at all counts as granted, so the cookie is set; say so in the help text. (b) With consent still pending at landing, the cookie can be written later from `addConsentListener` (the codes are still on the URL then); decide whether we want that (see open questions). Permission `access_consent`: read `ad_storage`, `analytics_storage`. |
| 1.8 | **Local storage.** `localStorage.getItem/setItem/removeItem`, permission `access_local_storage` (key list, read / write). | **confirmed** | Not needed. A cookie is enough, and local storage doesn't reach sGTM. |
| 1.9 | **Other APIs the template needs.** `copyFromDataLayer(key)` (permission `read_data_layer`), `getTimestampMillis`, `encodeUriComponent`, `JSON`, `sha256` (async, base64 / hex; no HMAC in the web sandbox), `logToConsole` (permission `logging`, debug only by default). | **confirmed** | The order token is forwarded as a string; the template computes nothing secret (there's no HMAC in the web sandbox anyway). Reading `clicksi_order` straight from the data layer needs `read_data_layer` for that key; a template field fed by a Data Layer Variable needs no permission. Use the field. |
| 1.10 | **Two triggers, one tag.** Not a sandbox API, but the template must know whether it runs for capture (any page) or purchase. | design detail | A template field "action" (`capture` / `purchase`), so the merchant adds the tag twice, or one tag on two triggers that checks the event name (`copyFromDataLayer('event')`). Pick one in GT3. |

## 2. Server (sGTM) template APIs

Sources: [Server-side tagging APIs](https://developers.google.com/tag-platform/tag-manager/server-side/api),
[Common event data](https://developers.google.com/tag-platform/tag-manager/server-side/common-event-data),
[Custom domain](https://developers.google.com/tag-platform/tag-manager/server-side/custom-domain),
[Send data to server-side Tag Manager](https://developers.google.com/tag-platform/tag-manager/server-side/send-data),
[Manual setup guide](https://developers.google.com/tag-platform/tag-manager/server-side/manual-setup-guide).

| # | Fact | Status | Effect on the design |
|---|---|---|---|
| 2.1 | **`sendHttpRequest(url, options, body)`** returns a promise of `{statusCode, headers, body}`; rejects with `{reason: 'failed' \| 'timed_out'}`. Options: `method` (default GET), `headers`, `timeout` (default 15000 ms), `authorization` (Google auth only). The body is a string. Permission `send_http` (allowed URLs). The page also says sandbox promises reject after 5 s if unresolved. | **confirmed** | POST with a JSON body and any header works. Use `timeout: 5000`. Permission `send_http`: `https://api.clicksi.io/*`. |
| 2.2 | **HMAC.** `hmacSha256(data, keyId, {outputEncoding: 'hex' \| 'base64' \| 'base64url'})` exists (image 1.0.0+, permission `use_custom_private_keys`). **The key can't come from the template:** `keyId` names a key in a JSON file on the tagging server, `{"keys": {"<keyId>": "<base64 key>"}}`, pointed to by the `SGTM_CREDENTIALS` environment variable. Also `sha256` / `sha256Sync` (plain hash, no key). | **differs** in part | T3 assumed "if sGTM can compute an HMAC, use the existing webhook". It can, but only after the merchant (or their host, e.g. Cloud Run, Stape) mounts a key file and sets `SGTM_CREDENTIALS` on every tagging server; a template field can't hold the key. The existing webhook is compatible: its signature is base64 `HMAC-SHA256(UTF-8(secret), raw body)` (`WebhookSignatureService`), so the key file holds `base64(UTF-8(secret))` and the template asks for `outputEncoding: 'base64'`. **Proposal:** default to the Bearer endpoint (`POST /integrations/gtm/events`, the server secret in a template field), and offer HMAC via the existing webhook as an "advanced" option for merchants who can set the key file. Owner decision (open question 1). |
| 2.3 | **Reading the order.** `getAllEventData()` / `getEventData(path)` (permission `read_event_data`). The common event data doc lists `value`, `currency`, `ip_override`, `user_agent`, `page_location`, `client_id`, `event_name`; it doesn't list `transaction_id`, `items`, `coupon`. Gallery server templates read `eventData.transaction_id` and `eventData.items` from the GA4 client (e.g. [stape-io/facebook-tag](https://github.com/stape-io/facebook-tag)). Consent arrives as `x-ga-gcs` in the event data. | `value` / `currency` **confirmed**; `transaction_id` / `items` / `coupon` = **live check** | Expected to work (Gallery templates rely on it). Every field stays a template field with these defaults (T4). |
| 2.4 | **Cookies in sGTM.** `getCookieValues(name, noDecode)` reads the incoming request's cookies (permission `get_cookies`). The GA4 client doesn't "forward" cookies: the **browser** sends them with the GA4 request when the tagging server is first-party (same origin or a subdomain of the shop, per the custom domain doc). On the default `*.run.app` / provider domain the cookie isn't sent. | **confirmed** (mechanism); the browser actually sending it = **live check** | §2.3 "the codes come from the request's cookies (`clicksi_attr`, forwarded by the web container)": the web container doesn't forward anything; the browser sends `clicksi_attr` only if sGTM is on the shop's domain. The fallback (event parameters) must be the documented path for other setups: the web template (or a GA4 event setting) adds `clicksi_tc` / `clicksi_s` to the `purchase` event. |
| 2.5 | **IP and user agent in sGTM.** `getRemoteAddress()` (best effort from `Forwarded` / `X-Forwarded-For`, "cannot guarantee that the result is accurate"), `getRequestHeader(name)` (permission `read_request` with header names), plus `ip_override` / `user_agent` in the event data. | **confirmed** | Not needed for T3. Optional later: send the buyer's IP / user agent with server purchases so fraud signals can run on them too. |
| 2.6 | **Refunds.** A refund happens in the shop admin, not in the buyer's browser, so the GA4 client never sees a `refund` from the site. Refunds reach sGTM only if the shop's server sends them, e.g. through the **Measurement Protocol client** (a separate client the merchant adds, with its own activation path). | **differs** | §2.3 "Refund: the GA4 `refund` event → the refund webhook" works only for shops that already send refunds server-side into their sGTM container. Say so in the docs; the order report (GT11) or the webhook stays the refund path for everyone else. |
| 2.7 | **Local server for testing.** Image `gcr.io/cloud-tagging-10302018/gtm-cloud-image:stable`; `CONTAINER_CONFIG` (from the server container: "Manually provision tagging server"); `RUN_AS_PREVIEW_SERVER=true` for the preview server; `PREVIEW_SERVER_URL` on the tagging server; `PORT` (default 8080); health at `/healthy`. The docs ask for an HTTPS URL in front of each server. | **confirmed**; HTTP on localhost = **live check** | Used by the live check below; no Cloud Run. |

## 3. Community Template Gallery

Sources: [Submit a template to the Gallery](https://developers.google.com/tag-platform/tag-manager/templates/gallery),
[Gallery developer terms](https://developers.google.com/tag-platform/tag-manager/templates/gallery-tos),
[Template style guide](https://developers.google.com/tag-platform/tag-manager/templates/style),
[Template tests](https://developers.google.com/tag-platform/tag-manager/templates/tests),
the official example repo [gtm-vendor-templates/example-community-template](https://github.com/gtm-vendor-templates/example-community-template).

| # | Fact | Status | Effect on the design |
|---|---|---|---|
| 3.1 | **Licence:** a file named `LICENSE` (all caps) at the root, containing **only** Apache 2.0. The developer terms grant Google a royalty-free licence and users Apache 2.0. | **confirmed** | GT6 as planned. |
| 3.2 | **Layout:** `template.tpl`, `metadata.yaml` and `LICENSE` at the **root** of the **main branch**; `README.md` recommended. "Each Git repository should only have **one** `template.tpl` file." `template.tpl` needs `categories` (up to 3) in `___INFO___`. Other files may sit next to them (Gallery repos carry `.github/`, `template.js`, etc.). | **differs** | T1 / GT6 put the web and the server template in one repo. The Gallery takes one template per repo, so: `clicksi.gtm-template` = the web template (+ snippet + signing snippets), and a **second public repo** (e.g. `clicksi.sgtm-template`) for the server template. Owner action: create it (open question 2). |
| 3.3 | **`metadata.yaml`:** `homepage`, `documentation`, `versions` (each `sha` of the commit whose `template.tpl` to publish, plus `changeNotes`), newest first. | **confirmed** | GT6. `documentation` points at the README (or a Clicksi help page). |
| 3.4 | **Tests** live in `template.tpl`, in a `___TESTS___` section (`scenarios:` with `name` / `code`, optional `setup:`), written in the editor's Tests tab with `runCode`, `assertApi`, `assertThat`, `mock`, `mockObject`, `fail`. The tests doc doesn't name the section, but exported templates carry it (e.g. stape-io/facebook-tag). Mocked APIs skip permission checks, and tests don't check field validation. Server templates have tests too. | **confirmed** | GT3 / GT4 tests live in the `.tpl`. CI can't run them (Google has no CLI runner), so CI only checks the file format and the snippet; say that in GT6. |
| 3.5 | **Review / updates:** submit at [tagmanager.google.com/gallery](https://tagmanager.google.com/gallery) → Submit Template → repo URL, signed in to GitHub with access to the repo; tick the Gallery terms on the editor's Info tab; keep GitHub Issues on. An update = a new `sha` at the top of `versions`; it shows "typically within 2 to 3 days", and users' containers update automatically. Deleting `LICENSE` or `metadata.yaml` removes the template. A repo moved by GitHub transfer keeps working. | **confirmed** | Owner actions as in §5 of the grooming doc; add "tick the terms on the Info tab". |
| 3.6 | **Web vs server templates in the Gallery:** the submission page doesn't mention server templates, but the Gallery lists them ([stape-io/facebook-tag](https://github.com/stape-io/facebook-tag), `"containerContexts": ["SERVER"]`, sections `___SANDBOXED_JS_FOR_SERVER___` / `___SERVER_PERMISSIONS___`). | **confirmed** in practice | Both templates can be listed, each from its own repo (3.2). |
| 3.7 | **Style guide:** name = organisation + function in Title Case ("Clicksi Conversion Tracking", "Clicksi Server Conversions"), no "Official" unless authorised; sentence-case labels and help text; lowerCamelCase field names; icon PNG / JPEG / GIF, square, 48–96 px, under 50 KB. | **confirmed** | GT3 / GT4 / GT6. |
| 3.8 | **Developer terms:** tell users the data goes to Clicksi and give a privacy notice; support published versions; Google may remove a template. | **confirmed** | README + template description link the Clicksi privacy notice (GT6). |

## 4. The redirect: where `VisitorHash` reads the IP and user agent

Sources: the code (paths below).

**Finding: the buyer's browser calls the redirect endpoint itself. No server of ours sits in between.**

- Web: `clicksi.web-platform/src/app/[locale]/(redirect)/r/[...slug]/page.tsx` renders `RedirectPage`
  (`src/components/features/redirect/RedirectPage.tsx`, `'use client'`). It calls `useLinkHooks().redirects.byShortCode`
  (`src/hooks/api/link-hooks.ts`), a `useMutation` started from `useEffect`, so it runs only in the browser, never
  during SSR. The request goes through `gatewayServiceCustomFetch` (`src/lib/orval/orval-fetch.ts`) to
  `NEXT_PUBLIC_API_GATEWAY_URL` (`https://dev-api.clicksi.io` etc.), i.e. browser → Cloudflare → Caddy → Gateway →
  LinkManagement. The page then opens `redirect_url` with `window.open` in the same browser. The session token is
  attached when the visitor is signed in, so `SelfClick` can read `IPlatformSession`.
- Unlike `/connect/token`, which the BFF calls from a Cloudflare Worker (FE request
  `2026-07-30-login-history-records-cloudflare-ip.md`), the redirect has no BFF hop.
- Backend: `LinkManagement.API/Controllers/RedirectController.cs` already reads `platformSession.IpAddress` and
  `platformSession.UserAgent` (lines 95–96) for the click stream. `PlatformSession.IpAddress` uses
  `HttpRequestInfoExtensions.GetClientIpAddress()` (leftmost `X-Forwarded-For` → `X-Real-IP` → peer). The Gateway
  passes the browser IP on as one forwarded hop (`Clicksi.Gateway.Tests/ProxyRoutingTests.cs`,
  `BehindTheEdgeProxy_ServiceSeesTheBrowserIpAndPublicHost_AsOneForwardedHop`). Smart store routing already depends on
  this IP being the visitor's.
- `collect` is called by the same kind of client: the shop page's browser (`sendPixel` / the snippet).

**So `VisitorHash` reads `platformSession.IpAddress` / `UserAgent` in `RedirectController`, as the design says; no
forwarded-header work is needed.** Three things the design doesn't cover yet:

1. **The mobile app calls the redirect itself.** `Clicksi.Mobile/src/app/r/[...slug].tsx` calls
   `GET /link-management/api/v1/redirect/{shortCode}` with the app's user agent
   (`ClicksiMobile/<version> (...)`, agreed in the mobile request `2026-11-24-mobile-app-user-agent-and-analytics.md`)
   and then opens the store in the **system browser** (`Linking.openURL`). Every purchase from an app click therefore
   has a different user agent from the click: `ClickDeviceMismatch` would flag all of them.
2. **In-app browsers** (Instagram, TikTok, …): the click comes from the webview's user agent; the web page tells the
   visitor to open the link in the external browser, where the purchase happens. Same false positive.
3. **One hash can't show "same browser, different IP".** §2.7 hashes `ip + "|" + user_agent` together but wants to show
   "same / different browser, same / different IP". That needs two hashes (or the parsed browser family + an IP hash).

Also: the leftmost `X-Forwarded-For` entry is whatever the client sent first, so a visitor can choose the IP that goes
into the hash. Fine for a heuristic signal; never a reason to refuse.

## 5. Corrections for the design

| Where | Now | Change to |
|---|---|---|
| grooming §2.2 "Send", questions T2 | "The web sandbox can't POST JSON (verify)" | Confirmed: the web sandbox has only GET requests (`sendPixel`, `injectScript`, `injectHiddenIframe`). `collect` answers a real 1×1 GIF with 200, or the tag's success callback never runs. |
| grooming §2.2 "Template permissions" | `get_url`, `get_cookies` / `set_cookies`, `send_pixel` | Add `access_consent` (read `ad_storage`, `analytics_storage`) and `logging`. `get_url`: query keys `clk_tc`, `clk_s`, `coupon`. `send_pixel`: `https://api.clicksi.io/integrations/gtm/collect*`. Optional `read_data_layer` only if the template reads the data layer itself (prefer fields). |
| grooming §2.2 "Capture" / T6 | cookie for 30 days | `domain: 'auto'`, `path: '/'`, `secure`, `SameSite=Lax`, `max-age` 30 days; Safari caps JS cookies at 7 days (help text). With no Consent Mode on the site, consent counts as granted. |
| grooming §2.3 "Purchase" | codes "from the request's cookies (`clicksi_attr`, forwarded by the web container)" | The browser sends `clicksi_attr` to sGTM only when the tagging server is on the shop's domain (same origin or subdomain). Otherwise the codes come from event parameters (`clicksi_tc`, `clicksi_s`) that the web side adds to the `purchase` event. |
| grooming §2.3 "Refund" | the GA4 `refund` event → refund webhook | Only when the shop's server sends refunds into its sGTM container (e.g. Measurement Protocol client); the browser never sees refunds. Otherwise GT11 / the webhook. |
| grooming §2.3 "Auth", questions T3 | "HMAC via the existing webhook if sGTM can compute it (verify), else Bearer" | sGTM has `hmacSha256`, but its key must live in a JSON key file on the tagging server (`SGTM_CREDENTIALS`), not in the template. Proposal: Bearer endpoint by default; the existing signed webhook as an advanced option (key file = `base64(UTF-8(secret))`, `outputEncoding: 'base64'`). Owner decides. |
| questions T1, grooming GT6 | "the `clicksi.gtm-template` repo holds two templates" | The Gallery allows one `template.tpl` per repo: web template in `clicksi.gtm-template`, server template in a new public repo (e.g. `clicksi.sgtm-template`). Add the repo to owner actions. |
| grooming §2.7 "What `clk_s` has today" | `LinkId`, `ClickTimestamp`, `Nonce`, `IsSandbox` | Also `LinkStoreId`, `RoutedStoreId`, `ForwardedFromLinkId` (`TrackingCodeService.SessionData`). |
| grooming §2.7 `VisitorHash`, "(verify in GT0)" | one hash of `ip + "\|" + user_agent`; unknown whether the FE calls the redirect | Settled: the browser (and the mobile app) call the redirect directly; read `IPlatformSession.IpAddress` / `UserAgent` in `RedirectController`. Store two short keyed hashes (user agent, IP) so the detail can say "same / different browser, same / different IP". Skip `ClickDeviceMismatch` when the click came from the app or an in-app webview (`UserAgentClientType` `MobileApp` / `InAppWebView`, already parsed by the backend), and add a `ClickClient` field (or flag) to `clk_s` for that. |
| grooming §5 owner actions 3–4 | a test site + an sGTM container on Cloud Run (~$45 / month) | For GT0 and GT3 / GT4 development: a web container + a server container, the tagging server run locally from the Docker image (no Cloud Run). Cloud Run (or any host) only for the DEV manual test of §6, if at all. |
| grooming GT6 "CI (template tests…)" | CI runs the template tests | Template tests run only in the GTM editor (no CLI runner). CI checks the files (`metadata.yaml`, `template.tpl` sections) and builds the snippet. |

## Live check plan

Done by the main session; nothing here is billable. Resources: **a Google account with Tag Manager**, **one GTM
account**, **one web container**, **one server container** (manually provisioned; no Cloud Run, no Google Cloud
project). Locally: Docker (the tagging server image) and any static file server for a test page on `http://localhost`.
The probes are `spike/web-probe.js` and `spike/server-probe.js`.

### A. Web container

1. Create a GTM account "Clicksi test" and a **Web** container. Put its snippet into a test page served on
   `http://localhost:5500/index.html` and a "thank you" page that pushes a GA4 purchase:
   `dataLayer.push({event: 'purchase', ecommerce: {transaction_id: 'T-1', value: 10, currency: 'EUR', coupon: 'TEST'}})`.
2. Templates → Tag templates → New. Fields: `mode` (drop-down `capture` / `purchase`), `endpoint`, `publishableKey`,
   `orderId`, `value`, `currency`, `padLength`. Paste `spike/web-probe.js`. Permissions:
   - Logs to console: always;
   - Reads URL: `query`, keys `clk_tc`, `clk_s`, `coupon`;
   - Sets a cookie: `clicksi_attr`, any domain / path, secure any, session any;
   - Reads cookie value(s): `clicksi_attr`;
   - Accesses consent state: `ad_storage`, `analytics_storage` (read);
   - Sends pixels: `https://dev-api.clicksi.io/*`.
3. Tags: "Probe capture" (mode `capture`, trigger All Pages); "Probe purchase" (mode `purchase`, trigger Custom Event
   `purchase`, endpoint `https://dev-api.clicksi.io/integrations/gtm/collect`, fields from Data Layer Variables
   `ecommerce.transaction_id`, `ecommerce.value`, `ecommerce.currency`).
4. **Capture:** Preview → open `http://localhost:5500/index.html?clk_tc=TC&clk_s=S&coupon=C`. Expect: the Console tab
   shows the codes, consent `true true` (no Consent Mode yet), "cookie set"; DevTools → Application → Cookies shows
   `clicksi_attr` with `Secure`, `SameSite=Lax`, expiry +30 days, domain `localhost`.
5. **Purchase pixel:** open the thank-you page (no codes in the URL). Expect in DevTools → Network a GET to
   `/integrations/gtm/collect?k=…&oid=T-1&v=10&cur=EUR&tc=TC&s=S&cp=C` (404 until GT1 exists, and the Console says
   `onFailure`: that is 1.2).
6. **URL length:** set `padLength` to 2000, 8000, 16000 and repeat step 5; note whether the request leaves the browser
   and what the server answers (Cloudflare / Caddy / Kestrel limits).
7. **Permission refusal:** change the endpoint to `https://example.com/x` → `sendPixel` must fail in the sandbox.
   Change it to `http://dev-api.clicksi.io/...` → must fail (https only).
8. **Consent:** add a Consent Initialization tag (Custom HTML:
   `<script>window.dataLayer=window.dataLayer||[];function gtag(){dataLayer.push(arguments);}gtag('consent','default',{ad_storage:'denied',analytics_storage:'denied'});</script>`),
   clear the cookie, repeat step 4. Expect: consent `false false`, no cookie. Then run
   `gtag('consent','update',{ad_storage:'granted',analytics_storage:'granted'})` in the console: the listener logs the
   change. Note how the tag's "Additional consent checks" setting behaves when set to `ad_storage`.
9. **Template tests:** in the template's Tests tab, write one test with `mock('setCookie', …)` and `assertApi`;
   export the template and confirm the `.tpl` has a `___TESTS___` section.

### B. Server container (local tagging server)

1. Create a **Server** container, choose **Manually provision tagging server**, copy the container config string.
2. Run the preview server and the tagging server locally (two containers, the same config string):
   ```bash
   docker run -d --name gt0-preview -p 8081:8080 -e CONTAINER_CONFIG='<config>' -e RUN_AS_PREVIEW_SERVER=true gcr.io/cloud-tagging-10302018/gtm-cloud-image:stable
   docker run -d --name gt0-tagging -p 8080:8080 -e CONTAINER_CONFIG='<config>' -e PREVIEW_SERVER_URL='http://host.docker.internal:8081' -v "<abs path>/keys.json:/app/keys.json:ro" -e SGTM_CREDENTIALS=/app/keys.json gcr.io/cloud-tagging-10302018/gtm-cloud-image:stable
   ```
   `keys.json`: `{"keys": {"clicksi": "dGVzdC1zZWNyZXQ="}}` (base64 of `test-secret`). Check `http://localhost:8080/healthy`
   → `ok`. Afterwards remove only these two containers (`docker rm -f gt0-preview gt0-tagging`).
3. Server container settings: server container URL `http://localhost:8080`. **Check:** does GTM accept an http URL and
   does Preview work against it? If not, the docs' HTTPS requirement applies, and a local HTTPS tunnel is an owner
   decision (no global installs).
4. In the web container add a Google tag (GA4, any test measurement id) with `server_container_url` =
   `http://localhost:8080` and a GA4 Event tag `purchase` on the purchase trigger, sending `transaction_id`, `value`,
   `currency`, `coupon`, `items` from the data layer (plus `clicksi_tc` / `clicksi_s` as event parameters from the
   cookie, for 2.4's fallback). Cookies on `localhost` aren't separated by port, so `clicksi_attr` reaches
   `localhost:8080`: this tests the same-site case.
5. Server templates → New, paste `spike/server-probe.js`, fields `endpoint`, `bearer`, `keyId`, `useHmac`. Permissions:
   reads event data (any key), reads cookie `clicksi_attr`, reads request (headers `user-agent`, `x-forwarded-for`,
   remote address), sends HTTP requests to `https://dev-api.clicksi.io/*`, uses custom private keys (`clicksi`),
   reads container data, logs to console. Tag on a trigger "Event Name equals purchase", endpoint
   `https://dev-api.clicksi.io/integrations/gtm/events`, `keyId` `clicksi`, `useHmac` on, bearer `test`.
6. Preview both containers, run web steps 4–5. In the server Preview, check:
   - the event data has `transaction_id`, `items`, `coupon` (2.3);
   - `getCookieValues('clicksi_attr')` returns the cookie (2.4);
   - `sha256Sync('abc')` = `ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad`;
   - `hmacSha256` of the fixed body `{"order_id":"T-1","amount":"10.00","currency":"EUR"}` with key `test-secret` =
     `WDY9B0xy9HgMD5WUg9j6bQ/djwLIG3okCpcVZXSwepg=` (2.2: the existing webhook's signature format);
   - the outgoing HTTP request in "Outgoing HTTP requests" carries the JSON body, `Authorization` and
     `X-Webhook-Signature` (2.1); the 404 from DEV is expected until GT1;
   - `getRemoteAddress()` / `user-agent` / `ip_override` (2.5).
7. Without the key file (restart the tagging container without `SGTM_CREDENTIALS`): what `hmacSha256` does (throws,
   or returns undefined) so GT4 handles it.

Record each result in this file (a "Live check results" section): what was run, what came out, and what it changes.

## Open questions for the owner

1. **T3 auth:** Bearer endpoint by default and the signed webhook (HMAC with a key file on the tagging server) as an
   advanced option, or Bearer only?
2. **Second repo:** create `clicksi.sgtm-template` (public, Apache 2.0) for the server template, since the Gallery
   allows one template per repo? Or keep the server template out of the Gallery (manual `.tpl` import)?
3. **Late consent:** if consent is granted after the landing page loaded (codes still on the URL), should the template
   write the cookie then (via `addConsentListener`)? The design says only "no cookie when denied".
4. **Mobile / in-app clicks and `ClickDeviceMismatch`:** agree to skip the signal for app and in-app-webview clicks
   (marked in `clk_s`), and to store two hashes (user agent, IP) instead of one?
5. **Live check access:** who creates the GTM account and containers (needs a Google sign-in), and is an HTTPS tunnel
   acceptable if GTM refuses `http://localhost` for the server container?

## Live check results: web container (2026-12-06)

Run in a real GTM web container (account "Clicksi (spike)", container "clicksi-spike-web", unpublished; Preview only)
against the local test site in `spike/test-site/` (served on `http://localhost:5500`), with the probe imported from
`spike/web-probe.tpl`. The server part (B) is skipped until GT4 (owner decision T8.5). Steps 6 (URL length) and 7
(permission refusal) were not run; the docs cover 7, and the real URLs stay far below any length limit.

| Plan step | Result |
|---|---|
| Import a `.tpl` | **Works.** The template editor's Import reads the file with its fields, all 6 permissions and the `___TESTS___` section. |
| 9. Template tests | **Confirmed.** Both tests in `___TESTS___` ran in the editor's Tests tab: "Executed 2 tests (SUCCESS)". They run only there, not from a command line. |
| 4. Capture | **Confirmed.** On `index.html?clk_tc=TC&clk_s=S&coupon=C` the probe read `TC S C`, consent read `true true` (no Consent Mode on the page = granted), and wrote `clicksi_attr`. The cookie: host-only (`domain:'auto'` on `localhost`), path `/`, `Secure`, `SameSite=Lax`, expiry +30 days, and `getCookieValues` reads it back on the next page. |
| 5. Purchase pixel | **Confirmed.** On the thank-you page (GA4 `purchase` pushed to the data layer) the tag fired on the Custom Event `purchase`, built the collect URL with the codes read from the cookie (103 chars), and `sendPixel` sent it; the failure callback ran because the endpoint doesn't exist yet and answers no image. So `collect` must return a real 1×1 GIF with 200, as in §1. |
| 8. Consent | **Confirmed.** With Consent Mode `default` denied: consent read `false false` and **no cookie** was written. When the page granted consent 2 s later, `addConsentListener` fired (`ad_storage true`). On the thank-you page the pixel went out **without codes** (99 chars) — the click was lost. This is why the web template writes the cookie in the consent listener when consent is granted after landing (T8.3). |

**Practical notes for GT3 / GT6:**
- Tag Assistant only reports the window it opens itself (or pages that window navigates to); a page opened separately
  with `gtm_debug` isn't in debug mode.
- The GA4 `purchase` event pushed before the GTM snippet is still picked up by a Custom Event trigger.
- The spike container is kept unpublished for GT3; delete it after GT3 if it is no longer needed.
