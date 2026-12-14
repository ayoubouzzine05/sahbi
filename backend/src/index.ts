// Entrypoint for `node dist/index.js` (Docker/Render) and for Vercel's zero-config
// Fastify support, which needs the entrypoint to import fastify itself.
import type { FastifyInstance } from 'fastify';
import { isBackupConfigured, isLiveConfigured, isLlmConfigured, isSearchConfigured, isSttConfigured, isTtsConfigured, loadConfig } from './config.js';
import { createLiveToken } from './live.js';
import { GeminiTtsProvider } from './providers/tts/gemini.js';
import { AnthropicProvider } from './providers/llm/anthropic.js';
import { GeminiProvider } from './providers/llm/gemini.js';
import { OpenAiProvider } from './providers/llm/openai.js';
import { BackupLlm, BACKUP_DARIJA_RULES } from './providers/llm/backup.js';
import type { LlmProvider } from './providers/llm/types.js';
import { BraveSearchProvider } from './providers/search/brave.js';
import { WikimediaImages } from './providers/images/wikimedia.js';
import { YoutubeFinder } from './providers/music/youtube.js';
import { FreeWebSearchProvider } from './providers/search/free.js';
import { GeminiGroundedSearchProvider } from './providers/search/gemini.js';
import { AzureSttProvider } from './providers/stt/azure.js';
import { GeminiSttProvider } from './providers/stt/gemini.js';
import { OpenAiSttProvider } from './providers/stt/openai.js';
import { AzureTtsProvider } from './providers/tts/azure.js';
import { PROMPT_TEMPLATE } from './prompt.generated.js';
import { buildServer } from './build-server.js';
import { getWeather } from './tools/weather.js';
import { getFootball } from './tools/football.js';

const config = loadConfig();
const promptTemplate = PROMPT_TEMPLATE;

let llm: LlmProvider | null = null;
if (isLlmConfigured(config)) {
  const opts = { apiKey: config.llm.apiKey, model: config.llm.model, baseUrl: config.llm.baseUrl, timeoutMs: config.llm.timeoutMs };
  const reasoningEffort = config.llm.reasoningEffort || undefined;
  llm =
    config.llm.provider === 'anthropic'
      ? new AnthropicProvider(opts)
      : config.llm.provider === 'gemini'
        ? new GeminiProvider({ ...opts, reasoningEffort, fallbackModels: config.llm.fallbackModels, hedgeMs: config.llm.hedgeMs, smartModel: config.llm.smartModel, smartHedgeMs: config.llm.smartHedgeMs })
        : new OpenAiProvider({ ...opts, reasoningEffort });
}

// Fast backup brain (Groq) when GROQ_API_KEY is set. With no main brain it
// becomes the only brain.
const backupLlm = isBackupConfigured(config)
  ? new OpenAiProvider({
      apiKey: config.llm.backup.apiKey,
      model: config.llm.backup.model,
      baseUrl: config.llm.backup.baseUrl,
      timeoutMs: config.llm.backup.timeoutMs,
      reasoningEffort: config.llm.backup.reasoningEffort || undefined,
    })
  : null;
const mainLlm = llm;
if (backupLlm) llm = mainLlm ? new BackupLlm(mainLlm, backupLlm, { backupAfterMs: config.llm.backup.afterMs, maxTokens: config.llm.backup.maxTokens }) : backupLlm;

const geminiKey = config.llm.provider === 'gemini' && config.llm.apiKey ? config.llm.apiKey : '';
const search = !isSearchConfigured(config)
  ? null
  : config.search.provider === 'brave'
    ? new BraveSearchProvider(config.search.apiKey)
    : config.search.provider === 'gemini' && geminiKey
      ? new GeminiGroundedSearchProvider({ apiKey: geminiKey, baseUrl: config.llm.baseUrl, models: config.search.geminiModels, timeoutMs: 25000 })
      : new FreeWebSearchProvider();
const wikimedia = new WikimediaImages();
const youtube = new YoutubeFinder({
  apiKey: config.search.youtubeApiKey || undefined,
  piped: config.search.pipedInstances,
  gemini: geminiKey ? { apiKey: geminiKey, baseUrl: config.llm.baseUrl, models: [config.llm.model, ...config.llm.fallbackModels] } : undefined,
});

/** Times the backup brain like GeminiProvider.probe (no user content without a sample). */
async function probeBackup(p: LlmProvider, model: string, sample?: { system: string; text: string }) {
  const t0 = Date.now();
  try {
    const res = await p.complete({
      system: sample ? sample.system + BACKUP_DARIJA_RULES : 'Reply with the single word: ok',
      messages: [{ role: 'user', content: [{ type: 'text', text: sample ? sample.text : 'ok?' }] }],
      tools: [],
      maxTokens: sample ? 600 : 50,
    });
    const text = res.content.filter((b) => b.type === 'text').map((b) => (b as { text: string }).text).join('').trim();
    return { model: `groq:${model}`, status: 200, ms: Date.now() - t0, ...(sample ? { text } : {}) };
  } catch (err) {
    return { model: `groq:${model}`, status: 'error', ms: Date.now() - t0, detail: err instanceof Error ? err.message.slice(0, 120) : 'error' };
  }
}

const app: FastifyInstance = buildServer({
  config,
  llm,
  search,
  youtube: youtube.mode === 'none' ? null : (q: string) => youtube.findWithStats(q),
  youtubeMode: youtube.mode,
  images: (q: string) => wikimedia.search(q),
  diag:
    mainLlm instanceof GeminiProvider || backupLlm
      ? async (sample) => [
          ...(mainLlm instanceof GeminiProvider ? await mainLlm.probe(sample) : []),
          ...(backupLlm ? [await probeBackup(backupLlm, config.llm.backup.model, sample)] : []),
        ]
      : null,
  stt: isSttConfigured(config)
    ? config.stt.provider === 'azure'
      ? new AzureSttProvider(config.stt.azureKey, config.stt.azureRegion)
      : config.stt.provider === 'gemini'
        ? new GeminiSttProvider({ apiKey: config.llm.apiKey, baseUrl: config.llm.baseUrl, models: config.stt.geminiModels, timeoutMs: 15000 })
        : new OpenAiSttProvider(config.stt.openaiKey, config.stt.openaiModel)
    : null,
  tts: !isTtsConfigured(config)
    ? null
    : config.tts.provider === 'gemini'
      ? new GeminiTtsProvider({ apiKey: config.llm.apiKey, baseUrl: config.llm.baseUrl, model: config.tts.geminiModel, timeoutMs: 20000 })
      : new AzureTtsProvider(config.tts.azureKey, config.tts.azureRegion, config.tts.defaultVoice),
  live: isLiveConfigured(config)
    ? (o) => createLiveToken({ apiKey: config.llm.apiKey, baseUrl: config.llm.baseUrl, model: config.live.model, timeoutMs: 15000 }, o)
    : null,
  weather: (city) => getWeather(city),
  football: (team) => getFootball(team, { key: process.env.SPORTSDB_KEY || '123' }),
  promptTemplate,
});

// No top-level await here: Vercel's launcher hangs (60 s, then 500) when the
// module awaits anything before calling listen().
app.listen({ port: config.port, host: config.host }).catch((err: unknown) => {
  console.error(err);
  process.exit(1);
});
