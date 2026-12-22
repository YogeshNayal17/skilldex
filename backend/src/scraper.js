import * as cheerio from 'cheerio';

const BASE = 'https://www.skills.sh';
const VIEWS = new Set(['all-time', 'trending', 'hot']);

const cache = new Map();

async function cached(key, ttlMs, fn) {
  const hit = cache.get(key);
  if (hit && hit.expires > Date.now()) return hit.value;
  const value = await fn();
  cache.set(key, { value, expires: Date.now() + ttlMs });
  if (cache.size > 500) cache.delete(cache.keys().next().value);
  return value;
}

export class UpstreamError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

async function fetchUpstream(path, as = 'text') {
  const res = await fetch(BASE + path, {
    headers: { 'user-agent': 'skill-app/1.0 (+https://www.skills.sh)' },
  });
  if (res.status === 404) throw new UpstreamError(404, 'Not found on skills.sh');
  if (!res.ok) throw new UpstreamError(502, `skills.sh responded with ${res.status}`);
  return as === 'json' ? res.json() : res.text();
}

function toSkill(raw) {
  const slug = raw.skillId ?? raw.slug;
  return {
    id: `${raw.source}/${slug}`,
    source: raw.source,
    slug,
    name: raw.name ?? slug,
    installs: raw.installs ?? null,
    ...(raw.description ? { description: raw.description } : {}),
    ...(raw.isOfficial ? { isOfficial: true } : {}),
    ...(typeof raw.change === 'number' ? { change: raw.change } : {}),
  };
}

function cleanText(s) {
  return s.replace(/\s+/g, ' ').trim();
}

export function getLeaderboard(view, page) {
  if (!VIEWS.has(view)) throw new UpstreamError(400, `view must be one of ${[...VIEWS].join(', ')}`);
  return cached(`board:${view}:${page}`, 60_000, async () => {
    let failure = null;
    try {
      const data = await fetchUpstream(`/api/skills/${view}/${page}`, 'json');
      const skills = (data.skills ?? []).map(toSkill);
      if (skills.length > 0 || page > 0) {
        const board = { view, page, hasMore: Boolean(data.hasMore), skills };
        if (page === 0) lastGoodBoards.set(view, board);
        return board;
      }
    } catch (err) {
      if (page > 0) throw err;
      failure = err;
    }

    // skills.sh sometimes serves an empty first page while search keeps working.
    console.warn(`leaderboard ${view} unavailable upstream: ${failure?.message ?? 'empty list'}`);
    const lastGood = lastGoodBoards.get(view);
    if (lastGood) return { ...lastGood, hasMore: false, stale: true };
    if (view === 'all-time') {
      const skills = await getPopularFromSearch();
      if (skills.length > 0) return { view, page, hasMore: false, stale: true, skills };
    }
    throw new UpstreamError(503, 'skills.sh is not returning this list right now. Try again later, or use search or a topic.');
  });
}

const lastGoodBoards = new Map();
const FALLBACK_QUERIES = ['skill', 'agent', 'design', 'react', 'ai', 'test', 'data', 'code'];

function getPopularFromSearch() {
  return cached('popular-from-search', 10 * 60_000, async () => {
    const results = await Promise.allSettled(FALLBACK_QUERIES.map((q) => search(q)));
    const byId = new Map();
    for (const r of results) {
      if (r.status !== 'fulfilled') continue;
      for (const s of r.value.skills) byId.set(s.id, s);
    }
    if (byId.size === 0) throw new UpstreamError(503, 'skills.sh is unavailable right now. Try again later.');
    return [...byId.values()].sort((a, b) => (b.installs ?? 0) - (a.installs ?? 0));
  });
}

export function search(q) {
  return cached(`search:${q.toLowerCase()}`, 60_000, async () => {
    const data = await fetchUpstream(`/api/search?q=${encodeURIComponent(q)}&limit=100`, 'json');
    return { query: q, skills: (data.skills ?? []).map(toSkill) };
  });
}

export function getTopics() {
  return cached('topics', 30 * 60_000, async () => {
    const $ = cheerio.load(await fetchUpstream('/topic'));
    const topics = [];
    $('a[href^="/topic/"]').each((_, el) => {
      const a = $(el);
      const slug = a.attr('href').split('/')[2];
      const texts = a.find('h2, h3, p, span, div').map((_, n) => cleanText($(n).text())).get().filter(Boolean);
      const countText = texts.find((t) => /^\d+ skills?$/.test(t));
      if (!countText || topics.some((t) => t.slug === slug)) return;
      const [title, description] = texts.filter((t) => t !== countText);
      topics.push({ slug, title, description: description ?? '', count: parseInt(countText, 10) });
    });
    return topics;
  });
}

export function getTopic(slug) {
  return cached(`topic:${slug}`, 30 * 60_000, async () => {
    const $ = cheerio.load(await fetchUpstream(`/topic/${encodeURIComponent(slug)}`));
    const skills = [];
    $('a.group[href]').each((_, el) => {
      const a = $(el);
      const parts = a.attr('href').split('/').filter(Boolean);
      if (parts[0] === 'site') parts.shift();
      if (parts.length < 2 || parts[0] === 'topic') return;
      const name = cleanText(a.find('h3').first().text());
      if (!name) return;
      skills.push({
        id: parts.join('/'),
        source: parts.slice(0, -1).join('/'),
        slug: parts.at(-1),
        name,
        installs: null,
        description: cleanText(a.children('p').last().text()),
      });
    });
    return {
      slug,
      title: cleanText($('h1').first().text()),
      description: cleanText($('header p').first().text()),
      skills,
    };
  });
}

function decodeFlightPayload(html) {
  let payload = '';
  for (const m of html.matchAll(/self\.__next_f\.push\(\[1,("(?:[^"\\]|\\.)*")\]\)/g)) {
    payload += JSON.parse(m[1]);
  }
  return payload;
}

// Text rows in the React Flight payload are `id:T<hex byte length>,<text>` and are not newline-terminated.
function extractTextChunks(payload) {
  const buf = Buffer.from(payload, 'utf8');
  const chunks = new Map();
  let pos = 0;
  while (pos < buf.length) {
    const colon = buf.indexOf(0x3a, pos);
    if (colon < 0) break;
    const id = buf.toString('utf8', pos, colon);
    if (!/^[0-9a-f]+$/.test(id)) {
      const nl = buf.indexOf(0x0a, pos);
      if (nl < 0) break;
      pos = nl + 1;
      continue;
    }
    if (buf[colon + 1] === 0x54) {
      const comma = buf.indexOf(0x2c, colon);
      const len = parseInt(buf.toString('utf8', colon + 2, comma), 16);
      chunks.set(id, buf.toString('utf8', comma + 1, comma + 1 + len));
      pos = comma + 1 + len;
    } else {
      const nl = buf.indexOf(0x0a, colon);
      if (nl < 0) break;
      pos = nl + 1;
    }
  }
  return chunks;
}

function resolveRef(value, chunks) {
  if (typeof value !== 'string') return '';
  if (/^\$[0-9a-f]+$/.test(value)) return chunks.get(value.slice(1)) ?? '';
  return value.replace(/^\$\$/, '$');
}

function extractSkillMd(html) {
  const payload = decodeFlightPayload(html);
  const m = payload.match(/"previewHtml":("(?:[^"\\]|\\.)*"),"restHtml":("(?:[^"\\]|\\.)*"|false|null)/);
  if (!m) return null;
  const chunks = extractTextChunks(payload);
  const preview = resolveRef(JSON.parse(m[1]), chunks);
  const rest = resolveRef(JSON.parse(m[2]), chunks);
  return preview + (rest ? '\n' + rest : '');
}

function sectionValue($, label) {
  const labelEl = $('div.uppercase')
    .filter((_, el) => cleanText($(el).text()) === label)
    .first();
  return labelEl.length ? labelEl.parent() : null;
}

export function getSkill(id) {
  return cached(`skill:${id}`, 5 * 60_000, async () => {
    const parts = id.split('/');
    const isWellKnown = parts.length === 2;
    const path = (isWellKnown ? '/site/' : '/') + parts.map(encodeURIComponent).join('/');
    const html = await fetchUpstream(path);
    const $ = cheerio.load(html);

    const command = cleanText($('button[title="Copy command to clipboard"] code').first().text()).replace(/^\$\s*/, '');

    const summaryHeader = $('div.uppercase').filter((_, el) => cleanText($(el).text()) === 'Summary').first();
    const summaryHtml = summaryHeader.length ? summaryHeader.next().find('.prose').first().html()?.trim() ?? '' : '';

    if (!command && !summaryHtml) throw new UpstreamError(404, 'Skill not found on skills.sh');

    let skillMdHtml = extractSkillMd(html);
    if (!skillMdHtml) {
      const mdHeader = $('span').filter((_, el) => $(el).text() === 'SKILL.md').first().parent();
      skillMdHtml = mdHeader.next().find('.prose').first().html()?.trim() ?? '';
    }

    const installsSection = sectionValue($, 'Installs');
    const weekly = installsSection?.find('svg[aria-label^="Weekly installs"]').attr('aria-label');
    const repoSection = sectionValue($, 'Repository');
    const starsSection = sectionValue($, 'GitHub Stars');
    const firstSeenSection = sectionValue($, 'First Seen');

    const audits = [];
    $('a[href*="/security/"]').each((_, el) => {
      const spans = $(el).find('span');
      const provider = cleanText(spans.eq(0).text());
      if (provider) audits.push({ provider, status: cleanText(spans.eq(1).text()) });
    });

    const topics = [];
    $('h1').first().next().find('a[href^="/topic/"]').each((_, el) => {
      topics.push({ slug: $(el).attr('href').split('/')[2], title: cleanText($(el).text()) });
    });

    return {
      id,
      source: parts.slice(0, -1).join('/'),
      slug: parts.at(-1),
      name: cleanText($('h1').first().text()) || parts.at(-1),
      url: BASE + path,
      topics,
      installCommand: command || null,
      summaryHtml,
      skillMdHtml,
      installs: installsSection ? cleanText(installsSection.children().eq(1).text()) : null,
      weeklyInstalls: weekly ? weekly.replace(/^Weekly installs:\s*/, '').split(', ').map((n) => parseInt(n.replace(/,/g, ''), 10)) : [],
      repository: repoSection ? { name: cleanText(repoSection.find('a').first().text()), url: repoSection.find('a').first().attr('href') ?? null } : null,
      githubStars: starsSection ? cleanText(starsSection.find('span').last().text()) : null,
      firstSeen: firstSeenSection ? cleanText(firstSeenSection.children().eq(1).text()) : null,
      audits,
    };
  });
}
