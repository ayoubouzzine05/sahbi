import { beforeEach, describe, expect, it } from 'vitest';
import { runChat, type ChatEvent } from '../src/brain/chat.js';
import { ChatRequestSchema } from '../src/brain/schema.js';
import { ScriptedLlm } from '../src/providers/llm/scripted.js';
import { clearFootballCache, getFootball, teamKey, toMatch, type FootballReport } from '../src/tools/football.js';
import { PROMPT, fakeWeather, goodReply, replyCall } from './helpers.js';

const last = {
  results: [
    { idEvent: '1', dateEvent: '2026-11-13', strTime: '20:00:00', strHomeTeam: 'Morocco', strAwayTeam: 'Niger', intHomeScore: '5', intAwayScore: '1', strLeague: 'African Cup of Nations Qualifying', strStatus: 'Match Finished' },
    { idEvent: '0', dateEvent: '2026-10-10', strTime: '19:00:00', strHomeTeam: 'Gabon', strAwayTeam: 'Morocco', intHomeScore: '0', intAwayScore: '2', strLeague: 'Friendlies', strStatus: 'FT' },
  ],
};
const next = { events: [{ idEvent: '2', dateEvent: '2027-03-24', strTime: '17:00:00', strHomeTeam: 'Gabon', strAwayTeam: 'Morocco', intHomeScore: null, intAwayScore: null, strLeague: 'AFCON Q', strStatus: 'Not Started' }] };
const table = { table: [{ intRank: '1', strTeam: 'CODM de Meknès', intPoints: '17', intPlayed: '8' }, { intRank: '3', strTeam: 'Wydad Casablanca', intPoints: '14', intPlayed: '8' }] };

function fakeFetch(calls: string[], fail = false): typeof fetch {
  return (async (url: string | URL) => {
    const u = String(url);
    calls.push(u);
    if (fail) return new Response('busy', { status: 429 });
    const body = u.includes('eventslast') ? last : u.includes('eventsnext') ? next : u.includes('lookuptable') ? table : {};
    return new Response(JSON.stringify(body), { status: 200, headers: { 'content-type': 'application/json' } });
  }) as typeof fetch;
}

describe('football', () => {
  beforeEach(() => clearFootballCache());

  it('understands Darija, Arabic and French team names', () => {
    expect(teamKey('lions')).toBe('morocco');
    expect(teamKey('المنتخب المغربي')).toBe('morocco');
    expect(teamKey('الوداد')).toBe('wydad');
    expect(teamKey('Raja')).toBe('raja');
    expect(teamKey('الرجاء البيضاوي')).toBe('raja');
    expect(teamKey('AS FAR')).toBe('far');
    expect(teamKey('nahdat berkane')).toBe('berkane');
    expect(teamKey('المغرب الفاسي')).toBe('mas');
    expect(teamKey('Barcelona')).toBeNull();
  });

  it('maps finished and upcoming matches', () => {
    expect(toMatch(last.results[0]!)).toMatchObject({ home: 'Morocco', home_score: 5, away_score: 1, finished: true, time_utc: '20:00' });
    expect(toMatch(next.events[0]!).finished).toBe(false);
  });

  it('team report: newest results first, next match, table for clubs only; cached', async () => {
    const calls: string[] = [];
    const now = Date.UTC(2026, 10, 16);
    const lions = await getFootball('lions', { fetchImpl: fakeFetch(calls), now });
    expect(lions.team.key).toBe('morocco');
    expect(lions.last[0]!.away).toBe('Niger');
    expect(lions.next[0]!.date).toBe('2027-03-24');
    expect(lions.table).toBeUndefined();
    const wac = await getFootball('wydad', { fetchImpl: fakeFetch(calls), now });
    expect(wac.table?.[1]!.team).toBe('Wydad Casablanca');
    expect(calls.some((c) => c.includes('s=2026-2027'))).toBe(true);
    const n = calls.length;
    await getFootball('lions', { fetchImpl: fakeFetch(calls), now: now + 60_000 });
    expect(calls.length).toBe(n);
  });

  it('a rate-limited upstream with no cache is an error', async () => {
    await expect(getFootball('raja', { fetchImpl: fakeFetch([], true), now: 1 })).rejects.toThrow();
  });

  it('the brain can call get_football and cites it as data', async () => {
    const report: FootballReport = { team: { id: '136139', name: 'Morocco', key: 'morocco' }, last: [], next: [], source: { title: 'TheSportsDB — Morocco', url: 'https://www.thesportsdb.com/team/136139' } };
    const llm = new ScriptedLlm([
      { content: [{ type: 'tool_use', id: 'f1', name: 'get_football', input: { team: 'lions' } }], stopReason: 'tool_use' },
      replyCall(goodReply),
    ]);
    const asked: string[] = [];
    const events: ChatEvent[] = [];
    for await (const e of runChat(ChatRequestSchema.parse({ message: 'chno dar lmontakhab?' }), {
      llm,
      search: null,
      weather: fakeWeather,
      football: async (t) => {
        asked.push(t);
        return report;
      },
      promptTemplate: PROMPT,
      tokenBudget: 3000,
      maxOutputTokens: 500,
    }))
      events.push(e);
    expect(asked).toEqual(['lions']);
    expect(llm.requests[0]!.tools.map((t) => t.name)).toContain('get_football');
    expect(events.some((e) => e.type === 'status' && e.phase === 'football')).toBe(true);
    const final = events.find((e) => e.type === 'final');
    expect(final?.type === 'final' && final.reply.sources[0]!.kind).toBe('data');
  });
});
