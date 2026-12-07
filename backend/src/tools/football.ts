import { expectOk, fetchWithRetry, type FetchLike } from '../http.js';
import { ServiceError } from '../errors.js';

/**
 * Football for MIMO's Moroccan pack: the Atlas Lions and Botola Pro clubs.
 * Data: TheSportsDB v1 JSON API (https://www.thesportsdb.com/documentation),
 * free key "123" (shared, rate limited, so results are cached). The free
 * key returns the last / next few matches of a team and the top of the
 * league table.
 */
export interface FootballMatch {
  id: string;
  date: string; // YYYY-MM-DD (UTC)
  time_utc: string | null; // HH:MM
  home: string;
  away: string;
  home_id: string;
  away_id: string;
  home_score: number | null;
  away_score: number | null;
  league: string;
  finished: boolean;
}

export interface FootballRow {
  rank: number;
  team: string;
  points: number;
  played: number;
}

export interface FootballReport {
  team: { id: string; name: string; key: string };
  last: FootballMatch[];
  next: FootballMatch[];
  table?: FootballRow[];
  source: { title: string; url: string };
}

/** Our team keys → TheSportsDB team id + display name. */
export const TEAMS: Record<string, { id: string; name: string }> = {
  morocco: { id: '136139', name: 'Morocco' },
  wydad: { id: '136402', name: 'Wydad Casablanca' },
  raja: { id: '136404', name: 'Raja Casablanca' },
  far: { id: '136403', name: 'FAR Rabat' },
  berkane: { id: '137425', name: 'RS Berkane' },
  fus: { id: '136410', name: 'FUS Rabat' },
  mas: { id: '136405', name: 'Maghreb Fez' },
  tetouan: { id: '136408', name: 'Moghreb Tétouan' },
  tanger: { id: '136414', name: 'IR Tanger' },
  husa: { id: '136409', name: 'Hassania Agadir' },
  kacm: { id: '136407', name: 'Kawkab Marrakech' },
  codm: { id: '136417', name: 'CODM Meknès' },
  dhj: { id: '137426', name: 'Difaâ El Jadida' },
  touarga: { id: '140801', name: 'Union Touarga' },
};

export const BOTOLA_LEAGUE_ID = '4520';

/** Darija / French / Arabic ways to name a team → our key. */
const ALIASES: Array<[RegExp, string]> = [
  // Before the national team: "المغرب الفاسي" / "Maghreb Fès" is a club.
  [/(\bmas\b|maghreb fe|المغرب الفاسي|fassi)/i, 'mas'],
  [/(lions|maroc|morocco|l?montakhab|lmuntakhab|المنتخب|الأسود|السود|اسود|المغرب|atlas|lmghrib|lmaghrib|national)/i, 'morocco'],
  [/(wydad|widad|wac|الوداد|وداد)/i, 'wydad'],
  [/(raja|rca|الرجاء|الرجا|رجاء)/i, 'raja'],
  [/(\bfar\b|jaych|jaich|army|الجيش|asfar)/i, 'far'],
  [/(berkane|rsb|بركان|نهضة بركان)/i, 'berkane'],
  [/(\bfus\b|fath|الفتح)/i, 'fus'],
  [/(tetouan|tétouan|matt?|تطوان)/i, 'tetouan'],
  [/(ittihad tanger|irt|tanger|tanja|طنجة|اتحاد طنجة)/i, 'tanger'],
  [/(husa|hassania|agadir|حسنية|أكادير|اكادير)/i, 'husa'],
  [/(kawkab|kacm|الكوكب|marrakech|mrakch|مراكش)/i, 'kacm'],
  [/(codm|meknes|meknès|مكناس)/i, 'codm'],
  [/(difaa|dhj|jadida|الدفاع|الجديدة)/i, 'dhj'],
  [/(touarga|تواركة)/i, 'touarga'],
];

/** The team key for what the user / the model wrote (null = unknown). */
export function teamKey(raw: string): string | null {
  const s = raw.trim();
  if (!s) return null;
  if (TEAMS[s.toLowerCase()]) return s.toLowerCase();
  for (const [re, key] of ALIASES) if (re.test(s)) return key;
  return null;
}

type RawEvent = {
  idEvent?: string;
  dateEvent?: string;
  strTime?: string | null;
  strHomeTeam?: string;
  strAwayTeam?: string;
  idHomeTeam?: string;
  idAwayTeam?: string;
  intHomeScore?: string | null;
  intAwayScore?: string | null;
  strLeague?: string;
  strStatus?: string | null;
};

function num(v: string | null | undefined): number | null {
  if (v === null || v === undefined || v === '') return null;
  const n = Number(v);
  return Number.isFinite(n) ? n : null;
}

export function toMatch(e: RawEvent): FootballMatch {
  const hs = num(e.intHomeScore);
  const as = num(e.intAwayScore);
  const status = (e.strStatus ?? '').toLowerCase();
  return {
    id: String(e.idEvent ?? ''),
    date: String(e.dateEvent ?? ''),
    time_utc: e.strTime ? e.strTime.slice(0, 5) : null,
    home: String(e.strHomeTeam ?? ''),
    away: String(e.strAwayTeam ?? ''),
    home_id: String(e.idHomeTeam ?? ''),
    away_id: String(e.idAwayTeam ?? ''),
    home_score: hs,
    away_score: as,
    league: String(e.strLeague ?? ''),
    finished: hs !== null && as !== null && !/(not started|ns|postponed|1h|2h|ht|live)/.test(status),
  };
}

const cache = new Map<string, { at: number; value: unknown }>();
const TTL_MS = 20 * 60 * 1000;

async function cachedJson(fetchImpl: FetchLike, url: string, now: number): Promise<unknown> {
  const hit = cache.get(url);
  if (hit && now - hit.at < TTL_MS) return hit.value;
  try {
    const res = await fetchWithRetry(fetchImpl, url, {}, { retries: 1, timeoutMs: 8000 });
    await expectOk(res, 'Football data');
    const value = (await res.json()) as unknown;
    cache.set(url, { at: now, value });
    if (cache.size > 200) cache.delete(cache.keys().next().value as string);
    return value;
  } catch (err) {
    // A stale answer beats none when the free key is rate limited.
    if (hit) return hit.value;
    throw err;
  }
}

/** Clears the cache (tests). */
export function clearFootballCache(): void {
  cache.clear();
}

/**
 * Last results, next matches and (for Botola clubs) the top of the table.
 * [team] = a key from TEAMS or a name / alias ("Lions", "الوداد", "raja").
 */
export async function getFootball(team: string, opts: { fetchImpl?: FetchLike; key?: string; now?: number } = {}): Promise<FootballReport> {
  const fetchImpl = opts.fetchImpl ?? fetch;
  const key = opts.key ?? '123';
  const now = opts.now ?? Date.now();
  const k = teamKey(team);
  if (!k) throw new ServiceError('bad_request', `Unknown team: ${team.slice(0, 40)}`, 404);
  const t = TEAMS[k]!;
  const base = `https://www.thesportsdb.com/api/v1/json/${encodeURIComponent(key)}`;
  const [lastRaw, nextRaw] = await Promise.all([
    cachedJson(fetchImpl, `${base}/eventslast.php?id=${t.id}`, now),
    cachedJson(fetchImpl, `${base}/eventsnext.php?id=${t.id}`, now).catch(() => ({ events: [] })),
  ]);
  const last = (((lastRaw as { results?: RawEvent[] }).results ?? []) as RawEvent[]).map(toMatch).sort((a, b) => b.date.localeCompare(a.date)).slice(0, 3);
  const next = (((nextRaw as { events?: RawEvent[] }).events ?? []) as RawEvent[]).map(toMatch).sort((a, b) => a.date.localeCompare(b.date)).slice(0, 2);
  let table: FootballRow[] | undefined;
  if (k !== 'morocco') {
    try {
      const y = new Date(now).getUTCFullYear();
      const m = new Date(now).getUTCMonth() + 1;
      const season = m >= 7 ? `${y}-${y + 1}` : `${y - 1}-${y}`;
      const raw = (await cachedJson(fetchImpl, `${base}/lookuptable.php?l=${BOTOLA_LEAGUE_ID}&s=${season}`, now)) as { table?: Array<Record<string, string>> };
      table = (raw.table ?? []).slice(0, 8).map((r) => ({ rank: Number(r.intRank), team: String(r.strTeam), points: Number(r.intPoints), played: Number(r.intPlayed) }));
    } catch {
      table = undefined;
    }
  }
  return {
    team: { id: t.id, name: t.name, key: k },
    last,
    next,
    ...(table && table.length ? { table } : {}),
    source: { title: `TheSportsDB — ${t.name}`, url: `https://www.thesportsdb.com/team/${t.id}` },
  };
}
