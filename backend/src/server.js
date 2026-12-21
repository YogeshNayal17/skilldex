import express from 'express';
import cors from 'cors';
import { getLeaderboard, getSkill, getTopic, getTopics, search, UpstreamError } from './scraper.js';

const app = express();
app.use(cors());

const wrap = (fn) => (req, res, next) => fn(req, res).then((body) => res.json(body)).catch(next);

app.get('/', (_req, res) => res.json({ name: 'skill-app backend', source: 'https://www.skills.sh' }));
app.get('/health', (_req, res) => res.json({ ok: true }));

app.get('/api/skills', wrap(async (req) => {
  const view = String(req.query.view ?? 'all-time');
  const page = Math.max(0, parseInt(req.query.page ?? '0', 10) || 0);
  return getLeaderboard(view, page);
}));

app.get('/api/search', wrap(async (req) => {
  const q = String(req.query.q ?? '').trim();
  if (q.length < 2) throw new UpstreamError(400, 'q must be at least 2 characters');
  return search(q);
}));

app.get('/api/topics', wrap(async () => ({ topics: await getTopics() })));

app.get('/api/topics/:slug', wrap(async (req) => getTopic(req.params.slug)));

app.get(/^\/api\/skill\/(.+)$/, wrap(async (req) => {
  const id = decodeURIComponent(req.params[0]).replace(/\/+$/, '');
  if (id.split('/').length < 2) throw new UpstreamError(400, 'skill id must look like owner/repo/skill');
  return getSkill(id);
}));

app.use((err, _req, res, _next) => {
  const status = err instanceof UpstreamError ? err.status : 500;
  if (status >= 500) console.error(err);
  res.status(status).json({ error: err.message ?? 'Internal error' });
});

const port = Number(process.env.PORT) || 3000;
app.listen(port, () => console.log(`skill-app backend listening on :${port}`));
