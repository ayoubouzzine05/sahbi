import { describe, expect, it } from 'vitest';
import { isBackupConfigured, loadConfig } from '../src/config.js';
import { BACKUP_DARIJA_RULES, BackupLlm } from '../src/providers/llm/backup.js';
import type { LlmProvider, LlmRequest, LlmResponse } from '../src/providers/llm/types.js';
import { ServiceError } from '../src/errors.js';
import { OpenAiProvider } from '../src/providers/llm/openai.js';

const text = (t: string): LlmResponse => ({ content: [{ type: 'text', text: t }], stopReason: 'end' });
const req: LlmRequest = { system: 'rules', messages: [{ role: 'user', content: [{ type: 'text', text: 'salam' }] }], tools: [], maxTokens: 100 };

/** A provider that answers (or fails) after `ms`. */
function fake(name: string, ms: number, out: LlmResponse | Error, seen: LlmRequest[] = []): LlmProvider & { calls: number } {
  const p = {
    name,
    calls: 0,
    complete(r: LlmRequest) {
      p.calls++;
      seen.push(r);
      return new Promise<LlmResponse>((resolve, reject) => setTimeout(() => (out instanceof Error ? reject(out) : resolve(out)), ms));
    },
  };
  return p;
}

describe('backup brain (Groq when Gemini is busy)', () => {
  it('a fast main answer is used; the backup is never called', async () => {
    const main = fake('gemini', 20, text('main'));
    const backup = fake('groq', 5, text('backup'));
    const b = new BackupLlm(main, backup, { backupAfterMs: 200 });
    expect(await b.complete(req)).toEqual(text('main'));
    expect(backup.calls).toBe(0);
    expect(b.lastBy).toBe('primary');
    expect(b.name).toBe('gemini');
  });

  it('main fails (429): the backup answers at once, with the extra Darija rules', async () => {
    const seen: LlmRequest[] = [];
    const main = fake('gemini', 10, new ServiceError('upstream_error', 'LLM returned HTTP 429', 502));
    const backup = fake('groq', 10, text('backup'), seen);
    const b = new BackupLlm(main, backup, { backupAfterMs: 5000 });
    const t0 = Date.now();
    expect(await b.complete(req)).toEqual(text('backup'));
    expect(Date.now() - t0).toBeLessThan(1000);
    expect(seen[0]!.system).toBe('rules' + BACKUP_DARIJA_RULES);
    expect(seen[0]!.maxTokens).toBe(100);
    expect(b.lastBy).toBe('backup');
  });

  it('main silent: the backup starts after backupAfterMs and wins', async () => {
    const main = fake('gemini', 3000, text('main'));
    const backup = fake('groq', 20, text('backup'));
    const used: string[] = [];
    const b = new BackupLlm(main, backup, { backupAfterMs: 100, onUse: (w) => used.push(w) });
    const t0 = Date.now();
    expect(await b.complete(req)).toEqual(text('backup'));
    const ms = Date.now() - t0;
    expect(ms).toBeGreaterThanOrEqual(100);
    expect(ms).toBeLessThan(1000);
    expect(used).toEqual(['backup']);
  });

  it('main answers while the backup is still running: main wins', async () => {
    const main = fake('gemini', 150, text('main'));
    const backup = fake('groq', 2000, text('backup'));
    const b = new BackupLlm(main, backup, { backupAfterMs: 50 });
    expect(await b.complete(req)).toEqual(text('main'));
    expect(backup.calls).toBe(1);
  });

  it('caps max_tokens for the Groq free tier', async () => {
    const seen: LlmRequest[] = [];
    const b = new BackupLlm(fake('gemini', 5, new Error('x')), fake('groq', 5, text('b'), seen), { backupAfterMs: 50, maxTokens: 700 });
    await b.complete({ ...req, maxTokens: 4096 });
    expect(seen[0]!.maxTokens).toBe(700);
  });

  it('both fail: the main error is reported', async () => {
    const mainErr = new ServiceError('upstream_timeout', 'Upstream timed out', 504);
    const main = fake('gemini', 30, mainErr);
    const backup = fake('groq', 10, new Error('groq down'));
    const b = new BackupLlm(main, backup, { backupAfterMs: 5 });
    await expect(b.complete(req)).rejects.toBe(mainErr);
  });

  it('backup fails first while main is still running: main still answers', async () => {
    const main = fake('gemini', 200, text('main'));
    const backup = fake('groq', 10, new Error('429'));
    const b = new BackupLlm(main, backup, { backupAfterMs: 10 });
    expect(await b.complete(req)).toEqual(text('main'));
  });

  it('a camera photo stays on the main brain unless it fails', async () => {
    const photo: LlmRequest = {
      ...req,
      messages: [{ role: 'user', content: [{ type: 'image', mime: 'image/jpeg', data: 'AAAA' }, { type: 'text', text: 'chno hada?' }] }],
    };
    const main = fake('gemini', 300, text('main'));
    const backup = fake('groq', 5, text('backup'));
    expect(await new BackupLlm(main, backup, { backupAfterMs: 20 }).complete(photo)).toEqual(text('main'));
    expect(backup.calls).toBe(0);
    const broken = fake('gemini', 10, new Error('503'));
    expect(await new BackupLlm(broken, backup, { backupAfterMs: 20 }).complete(photo)).toEqual(text('backup'));
  });

  it('afterMs 0 = backup only on failure', async () => {
    const main = fake('gemini', 300, text('main'));
    const backup = fake('groq', 5, text('backup'));
    expect(await new BackupLlm(main, backup, { backupAfterMs: 0 }).complete(req)).toEqual(text('main'));
    expect(backup.calls).toBe(0);
  });
});

describe('backup config', () => {
  it('off without GROQ_API_KEY; Groq defaults with it', () => {
    expect(isBackupConfigured(loadConfig({ LLM_API_KEY: 'AQ.k' }))).toBe(false);
    const c = loadConfig({ LLM_API_KEY: 'AQ.k', GROQ_API_KEY: 'gsk_x' });
    expect(isBackupConfigured(c)).toBe(true);
    expect(c.llm.backup).toMatchObject({ model: 'openai/gpt-oss-120b', baseUrl: 'https://api.groq.com/openai', afterMs: 6000, reasoningEffort: 'low', maxTokens: 700 });
    expect(loadConfig({ GROQ_API_KEY: 'gsk_x', GROQ_BACKUP_AFTER_MS: '0' }).llm.backup.afterMs).toBe(0);
    expect(loadConfig({ GROQ_API_KEY: 'gsk_x', GROQ_MODEL: 'qwen/qwen3.8-27b', GROQ_BACKUP_AFTER_MS: '4000' }).llm.backup).toMatchObject({ model: 'qwen/qwen3.8-27b', afterMs: 4000 });
  });
});

describe('Groq tool_use_failed recovery', () => {
  const tools = [
    { name: 'web_search', description: 'search', input_schema: { type: 'object', required: ['query'] } },
    { name: 'sahbi_reply', description: 'reply', input_schema: { type: 'object', required: ['display_text', 'tts_text'] } },
  ];
  const failed = (gen: unknown) =>
    new Response(JSON.stringify({ error: { code: 'tool_use_failed', message: "attempted to call tool 'json'", failed_generation: JSON.stringify(gen) } }), { status: 400 });
  const provider = (res: Response) => new OpenAiProvider({ apiKey: 'k', model: 'm', baseUrl: 'https://api.groq.com/openai', timeoutMs: 2000 }, (async () => res) as unknown as typeof fetch);
  const r: LlmRequest = { ...req, tools };

  it('a reply sent as tool "json" becomes sahbi_reply', async () => {
    const args = { display_text: 'ma tkhafch!', tts_text: 'ma tkhafch!', emotion: 'happy', actions: [] };
    const out = await provider(failed({ name: 'json', arguments: args })).complete(r);
    expect(out.stopReason).toBe('tool_use');
    expect(out.content[0]).toMatchObject({ type: 'tool_use', name: 'sahbi_reply', input: args });
  });

  it('string arguments and known tool names are kept', async () => {
    const out = await provider(failed({ name: 'web_search', arguments: JSON.stringify({ query: 'tokyo' }) })).complete(r);
    expect(out.content[0]).toMatchObject({ name: 'web_search', input: { query: 'tokyo' } });
  });

  it('other 400s still fail', async () => {
    await expect(provider(failed({ name: 'json', arguments: { foo: 1 } })).complete(r)).rejects.toThrow('HTTP 400');
    await expect(provider(new Response('{"error":{"code":"invalid"}}', { status: 400 })).complete(r)).rejects.toThrow('HTTP 400');
  });
});
