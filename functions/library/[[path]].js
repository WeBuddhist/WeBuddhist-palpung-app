// Cloudflare Pages Function for the two web apps: preview.webuddhist.com
// (testing server) and prod-preview.webuddhist.com (prod server).
//
// Proxies /library/v2/... to the site's library and adds its API key, so the
// key stays a Cloudflare secret and never reaches the browser. The web build's
// LIBRARY_API_URL is "/library" (see .github/workflows/web-preview.yml); the
// mobile apps call the library directly and don't use this.
//
// Secret: LIBRARY_API_KEY on each Pages project (Settings → Variables and
// secrets, Production): the testing library key on webuddhist-preview, the prod
// one on webuddhist-prod-preview. Set it with
//   npx wrangler pages secret put LIBRARY_API_KEY --project-name=<project>
//
// `wrangler pages deploy` picks this folder up from the repository root.

// Each site's library, picked by the host the request came to. Only these
// hosts are served, so the testing site can't reach the prod library or the
// other way round. A *.pages.dev name also covers its deploy URLs
// (<hash>.webuddhist-preview.pages.dev).
const TESTING_LIBRARY = 'https://testing.library.webuddhist.com/api';
// The prod library has no /api prefix (ci/scripts/create_env_files.sh).
const PROD_LIBRARY = 'https://library-prod.webuddhist.com';
const SITES = [
  {
    hosts: ['preview.webuddhist.com', 'webuddhist-preview.pages.dev'],
    library: TESTING_LIBRARY,
  },
  {
    hosts: ['prod-preview.webuddhist.com', 'webuddhist-prod-preview.pages.dev'],
    library: PROD_LIBRARY,
  },
];

// The app only reads from the library (GET /v2/...). Anything else is refused,
// so the proxy can't be used to write with the key.
const ALLOWED_METHODS = new Set(['GET', 'HEAD']);

// Request headers passed on; everything else (cookies, the visitor's own
// X-API-Key) is dropped.
const FORWARDED_HEADERS = [
  'accept',
  'accept-language',
  'if-none-match',
  'if-modified-since',
];

const REDIRECT_STATUSES = new Set([301, 302, 303, 307, 308]);
const MAX_REDIRECTS = 3;

export async function onRequest({ request, env }) {
  if (!ALLOWED_METHODS.has(request.method)) {
    return new Response('Method not allowed', {
      status: 405,
      headers: { allow: 'GET, HEAD' },
    });
  }

  const segments = pathSegments(request.url);
  if (!segments || segments[0] !== 'v2') {
    return new Response('Not found', { status: 404 });
  }

  const library = libraryFor(request.url);
  if (!library) {
    return new Response('Not found', { status: 404 });
  }

  if (!env.LIBRARY_API_KEY) {
    return new Response('Library key is not configured', { status: 500 });
  }

  let target = new URL(`${library}/${segments.map(encodeURIComponent).join('/')}`);
  target.search = new URL(request.url).search;

  const headers = new Headers();
  for (const name of FORWARDED_HEADERS) {
    const value = request.headers.get(name);
    if (value) headers.set(name, value);
  }
  headers.set('x-api-key', env.LIBRARY_API_KEY);

  // Redirects are followed by hand. fetch's own 'follow' would resend the
  // X-API-Key header to wherever a Location points, even another host or
  // plain http. Only a redirect that stays inside the library's /v2 is
  // followed, always over https; anything else answers 502.
  let upstream;
  for (let hop = 0; ; hop++) {
    upstream = await fetch(target, {
      method: request.method,
      headers,
      redirect: 'manual',
    });
    if (!REDIRECT_STATUSES.has(upstream.status)) break;

    const next = hop < MAX_REDIRECTS ? sameLibraryUrl(upstream, target, library) : null;
    if (!next) return new Response('Bad gateway', { status: 502 });
    target = next;
  }

  const response = new Response(upstream.body, upstream);
  response.headers.delete('set-cookie');
  return response;
}

// The library of the site the request came to, or null for any other host.
function libraryFor(url) {
  const host = new URL(url).hostname;
  for (const site of SITES) {
    for (const name of site.hosts) {
      if (host === name) return site.library;
      if (name.endsWith('.pages.dev') && host.endsWith(`.${name}`)) {
        return site.library;
      }
    }
  }
  return null;
}

// The path after /library/, as decoded segments, or null when it isn't a
// plain path: an empty, "." or ".." segment, a bad %-escape, or a segment
// that decodes to a slash or backslash (e.g. "..%2F..%2Fv1"). Read from the
// raw URL so the check doesn't depend on how Pages decodes params.path.
function pathSegments(url) {
  const raw = new URL(url).pathname.replace(/^\/library\/?/, '');
  if (!raw) return null;
  const segments = [];
  for (const part of raw.split('/')) {
    let segment;
    try {
      segment = decodeURIComponent(part);
    } catch {
      return null;
    }
    if (
      segment === '' ||
      segment === '.' ||
      segment === '..' ||
      /[\/\\]/.test(segment)
    ) {
      return null;
    }
    segments.push(segment);
  }
  return segments;
}

// Where a redirect from the library points, forced to https, when it stays on
// the library host under its /v2 (/api/v2 on testing); otherwise null.
function sameLibraryUrl(response, from, library) {
  const location = response.headers.get('location');
  if (!location) return null;
  let next;
  try {
    next = new URL(location, from);
  } catch {
    return null;
  }
  const upstream = new URL(library);
  if (next.hostname !== upstream.hostname) return null;
  if (next.protocol !== 'https:' && next.protocol !== 'http:') return null;
  if (next.username || next.password) return null;
  next.protocol = 'https:';
  next.port = '';
  // "/api" on testing, "" on prod, whose pathname is "/".
  const base = upstream.pathname.replace(/\/$/, '');
  if (!next.pathname.startsWith(`${base}/v2/`)) return null;
  return next;
}
