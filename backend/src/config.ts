import { createHash } from 'node:crypto';
/**
 * Runtime configuration. Every value comes from environment variables
 * (see ../.env.example). Secrets are never logged and never returned by any route.
 */
export interface Config {
  port: number;
  host: string;
  authSecret: string;
  corsOrigins: string[];
  rateLimitPerMinute: number;
  jsonBodyLimitBytes: number;
  audioBodyLimitBytes: number;
  /** /v1/chat may carry one camera photo. */
  chatBodyLimitBytes: number;
  llm: {
    provider: 'anthropic' | 'openai' | 'gemini' | 'none';
    model: string;
    apiKey: string;
    baseUrl: string;
    timeoutMs: number;
    /** Gemini only: models tried after `model` (LLM_FALLBACK_MODELS, comma-separated; 'none' disables). */
    fallbackModels: string[];
    /** Gemini: start the next model in parallel after this many ms without an answer (0 = off). */
    hedgeMs: number;
    /** Gemini: model tried first for 'smart' requests (most natural Darija); '' = off. */
    smartModel: string;
    /** Gemini: wait this long for the smart model before starting the fast chain in parallel. */
    smartHedgeMs: number;
    maxOutputTokens: number;
    /** Optional OpenAI-style reasoning_effort (e.g. 'low'); sent only when set. */
    reasoningEffort: string;
    /**
     * Fast backup brain (Groq, OpenAI-compatible): answers when the main model
     * fails, or in parallel when it is silent for `afterMs`. Off without GROQ_API_KEY.
     */
    backup: { apiKey: string; model: string; baseUrl: string; afterMs: number; timeoutMs: number; reasoningEffort: string; maxTokens: number };
  };
  search: { provider: 'brave' | 'gemini' | 'free' | 'none'; apiKey: string; geminiModels: string[]; youtubeApiKey: string; pipedInstances: string[] };
  stt: { provider: 'azure' | 'openai' | 'gemini' | 'none'; azureKey: string; azureRegion: string; openaiKey: string; openaiModel: string; geminiModels: string[] };
  tts: { provider: 'azure' | 'gemini' | 'none'; azureKey: string; azureRegion: string; defaultVoice: string; geminiModel: string };
  live: { model: string; enabled: boolean };
  contextTokenBudget: number;
}

function str(env: NodeJS.ProcessEnv, key: string, fallback = ''): string {
  const v = env[key];
  return v === undefined || v.trim() === '' ? fallback : v.trim();
}

function int(env: NodeJS.ProcessEnv, key: string, fallback: number): number {
  const v = Number.parseInt(str(env, key), 10);
  return Number.isFinite(v) && v > 0 ? v : fallback;
}

function oneOf<T extends string>(value: string, allowed: readonly T[], fallback: T): T {
  return (allowed as readonly string[]).includes(value) ? (value as T) : fallback;
}

/** Gemini through its native API (https://ai.google.dev/api/generate-content). */
export const GEMINI_PRESET = {
  baseUrl: 'https://generativelanguage.googleapis.com',
  // All free-tier models per https://ai.google.dev/gemini-api/docs/pricing (checked 2026-11-18).
  // gemini-3.8-flash answered 503 repeatedly on the live deploy, hence a chain.
  // Live probe on homy-vert (GET /v1/diag/llm, 2026-11-21): gemini-4-hydrogen and
  // gemini-3.8-flash hung for 30 s even on a one-word prompt; 3.5-flash-lite answered in 0.75 s.
  // Second probe: 3.6-flash hung too, 3.8-flash 503 "high demand"; 3.5-flash-lite 0.7–9.7 s,
  // 3.1-flash-lite 2.3 s. The lite models go first; hedging covers a slow one.
  model: 'gemini-3.5-flash-lite',
  fallbackModels: ['gemini-3.1-flash-lite', 'gemini-3.6-flash', 'gemini-4-hydrogen', 'gemini-3.8-flash'],
  timeoutMs: 20000, // per model; the app waits ~45 s per request
  reasoningEffort: 'low',
  // Darija probe (GET /v1/diag/llm?q=, 2026-11-16): 4-hydrogen wrote by far the most natural
  // Casablanca Darija (3–5 s); the lite models answer in ~1 s but invent words and facts.
  smartModel: 'gemini-4-hydrogen',
  smartHedgeMs: 6000,
  // Fast, cheap models first for transcription; the chat models after them.
  sttModels: ['gemini-3.5-flash-lite', 'gemini-3.1-flash-lite', 'gemini-3.8-flash'],
  ttsModel: 'gemini-3.8-flash-tts', // free tier (pricing page, 2026-11-18)
  liveModel: 'gemini-3.8-live', // free tier (pricing page, 2026-11-18)
  // Google Search grounding is free (500 RPD shared) only on 2.5 Flash / Flash-Lite (pricing page, 2026-11-19).
  // 2.5 models are 'no longer available to new users' (Google 404, 2026-11-19); 3.x is tried after them.
  searchModels: ['gemini-2.5-flash-lite', 'gemini-2.5-flash', 'gemini-3.5-flash-lite'],
  maxOutputTokens: 4096, // thinking tokens count towards output
} as const;

/**
 * Groq as a fast backup brain (free tier: 30 requests/min, 1,000/day, 200K tokens/day).
 * Probe 2026-11-16 with the MIMO prompt: gpt-oss-120b 0.5–0.7 s for a full answer
 * with decent Darija (some fus7a); gpt-oss-20b / qwen3.8-27b / allam-2-7b faster
 * but much weaker Darija. Gemini 4 Hydrogen stays the main brain (3–4 s, best Darija).
 */
export const GROQ_PRESET = {
  baseUrl: 'https://api.groq.com/openai',
  model: 'openai/gpt-oss-120b',
  afterMs: 6000,
  maxTokens: 700, // free tier: 8K tokens/min incl. max_tokens
  timeoutMs: 15000,
  reasoningEffort: 'low',
} as const;

/**
 * Gemini is selected by LLM_PROVIDER=gemini, or automatically when no provider
 * is set and the key looks like a Google key (standard "AIza…" or the auth keys
 * "AQ.…" that AI Studio issues since 2026-05-28), so a one-field
 * deploy (just LLM_API_KEY) works. Explicit LLM_* values always win.
 */
function usesGemini(env: NodeJS.ProcessEnv): boolean {
  const p = str(env, 'LLM_PROVIDER').toLowerCase();
  const key = str(env, 'LLM_API_KEY');
  return p === 'gemini' || (p === '' && (key.startsWith('AIza') || key.startsWith('AQ.')));
}

/** Stable per-deployment secret derived from the LLM key when AUTH_SECRET is unset
 *  (serverless instances must agree on it; rotating the key rotates tokens). */
export function derivedAuthSecret(apiKey: string): string {
  return apiKey ? createHash('sha256').update(`sahbi-auth-v1:${apiKey}`).digest('hex') : '';
}

function fallbackModels(env: NodeJS.ProcessEnv, gemini: boolean): string[] {
  const raw = str(env, 'LLM_FALLBACK_MODELS');
  if (raw.toLowerCase() === 'none') return [];
  if (raw) return raw.split(',').map((m) => m.trim()).filter(Boolean);
  return gemini ? [...GEMINI_PRESET.fallbackModels] : [];
}

export function loadConfig(env: NodeJS.ProcessEnv = process.env): Config {
  const gemini = usesGemini(env);
  const llmProvider = gemini ? 'gemini' : oneOf(str(env, 'LLM_PROVIDER', 'none'), ['anthropic', 'openai', 'none'] as const, 'none');
  const defaultBase = gemini ? GEMINI_PRESET.baseUrl : llmProvider === 'anthropic' ? 'https://api.anthropic.com' : 'https://api.openai.com';
  const azureRegion = str(env, 'AZURE_SPEECH_REGION');
  const azureKey = str(env, 'AZURE_SPEECH_KEY');
  return {
    port: int(env, 'PORT', 8080),
    host: str(env, 'HOST', '0.0.0.0'),
    authSecret: str(env, 'AUTH_SECRET') || derivedAuthSecret(str(env, 'LLM_API_KEY')),
    corsOrigins: str(env, 'CORS_ORIGINS')
      .split(',')
      .map((s) => s.trim())
      .filter(Boolean),
    rateLimitPerMinute: int(env, 'RATE_LIMIT_PER_MINUTE', 30),
    jsonBodyLimitBytes: int(env, 'JSON_BODY_LIMIT_BYTES', 64 * 1024),
    audioBodyLimitBytes: int(env, 'AUDIO_BODY_LIMIT_BYTES', 2 * 1024 * 1024),
    chatBodyLimitBytes: int(env, 'CHAT_BODY_LIMIT_BYTES', 1536 * 1024),
    llm: {
      provider: llmProvider,
      model: str(env, 'LLM_MODEL', gemini ? GEMINI_PRESET.model : ''),
      apiKey: str(env, 'LLM_API_KEY'),
      baseUrl: str(env, 'LLM_BASE_URL', defaultBase),
      timeoutMs: int(env, 'LLM_TIMEOUT_MS', gemini ? GEMINI_PRESET.timeoutMs : 30000),
      fallbackModels: fallbackModels(env, gemini),
      hedgeMs: gemini ? Number.parseInt(str(env, 'LLM_HEDGE_MS', '3500'), 10) || 0 : 0,
      smartModel: gemini ? (str(env, 'LLM_SMART_MODEL', GEMINI_PRESET.smartModel).toLowerCase() === 'none' ? '' : str(env, 'LLM_SMART_MODEL', GEMINI_PRESET.smartModel)) : '',
      smartHedgeMs: gemini ? int(env, 'LLM_SMART_HEDGE_MS', GEMINI_PRESET.smartHedgeMs) : 0,
      maxOutputTokens: int(env, 'LLM_MAX_OUTPUT_TOKENS', gemini ? GEMINI_PRESET.maxOutputTokens : 800),
      reasoningEffort: str(env, 'LLM_REASONING_EFFORT', gemini ? GEMINI_PRESET.reasoningEffort : ''),
      backup: {
        apiKey: str(env, 'GROQ_API_KEY'),
        model: str(env, 'GROQ_MODEL', GROQ_PRESET.model),
        baseUrl: str(env, 'GROQ_BASE_URL', GROQ_PRESET.baseUrl),
        // 0 = only when the main model fails.
        afterMs: str(env, 'GROQ_BACKUP_AFTER_MS') === '0' ? 0 : int(env, 'GROQ_BACKUP_AFTER_MS', GROQ_PRESET.afterMs),
        maxTokens: int(env, 'GROQ_MAX_TOKENS', GROQ_PRESET.maxTokens),
        timeoutMs: int(env, 'GROQ_TIMEOUT_MS', GROQ_PRESET.timeoutMs),
        reasoningEffort: str(env, 'GROQ_REASONING_EFFORT', GROQ_PRESET.reasoningEffort),
      },
    },
    search: {
      // Default: Brave when its key exists, else free Wikipedia + GDELT (no key). 'gemini' = Google Search grounding (not free for new accounts).
      provider: oneOf(
        str(env, 'SEARCH_PROVIDER', str(env, 'BRAVE_SEARCH_API_KEY') ? 'brave' : 'free'),
        ['brave', 'gemini', 'free', 'none'] as const,
        'none',
      ),
      apiKey: str(env, 'BRAVE_SEARCH_API_KEY'),
      geminiModels: str(env, 'GEMINI_SEARCH_MODELS', GEMINI_PRESET.searchModels.join(','))
        .split(',')
        .map((m) => m.trim())
        .filter(Boolean),
      youtubeApiKey: str(env, 'YOUTUBE_API_KEY'),
      // Public Piped API instances for keyless YouTube search ('none' disables).
      pipedInstances:
        str(env, 'PIPED_INSTANCES', 'https://api.piped.private.coffee') === 'none'
          ? []
          : str(env, 'PIPED_INSTANCES', 'https://api.piped.private.coffee')
              .split(',')
              .map((s) => s.trim())
              .filter((s) => /^https:\/\//.test(s)),
    },
    stt: {
      // Gemini audio understanding is used automatically with a Gemini key (free, good with Darija).
      provider: oneOf(str(env, 'STT_PROVIDER', gemini ? 'gemini' : 'none'), ['azure', 'openai', 'gemini', 'none'] as const, 'none'),
      azureKey,
      azureRegion,
      openaiKey: str(env, 'OPENAI_STT_API_KEY'),
      openaiModel: str(env, 'OPENAI_STT_MODEL'),
      geminiModels: str(env, 'GEMINI_STT_MODELS', GEMINI_PRESET.sttModels.join(','))
        .split(',')
        .map((s) => s.trim())
        .filter(Boolean),
    },
    tts: {
      // Gemini TTS is used automatically with a Gemini LLM key unless TTS_PROVIDER says otherwise.
      provider: oneOf(str(env, 'TTS_PROVIDER', gemini ? 'gemini' : 'none'), ['azure', 'gemini', 'none'] as const, 'none'),
      azureKey,
      azureRegion,
      defaultVoice: str(env, 'AZURE_TTS_VOICE', 'ar-MA-JamalNeural'),
      geminiModel: str(env, 'GEMINI_TTS_MODEL', GEMINI_PRESET.ttsModel),
    },
    live: {
      // Live camera/voice mode (Gemini Live API through ephemeral tokens). Gemini only.
      model: str(env, 'GEMINI_LIVE_MODEL', GEMINI_PRESET.liveModel),
      enabled: gemini && str(env, 'LIVE_ENABLED', 'true') !== 'false',
    },
    contextTokenBudget: int(env, 'CONTEXT_TOKEN_BUDGET', 3000),
  };
}

export function isBackupConfigured(c: Config): boolean {
  return c.llm.backup.apiKey !== '' && c.llm.backup.model !== '';
}
export function isLlmConfigured(c: Config): boolean {
  return c.llm.provider !== 'none' && c.llm.apiKey !== '' && c.llm.model !== '';
}
export function isSearchConfigured(c: Config): boolean {
  if (c.search.provider === 'brave') return c.search.apiKey !== '';
  if (c.search.provider === 'free') return true;
  return c.search.provider === 'gemini' && c.llm.provider === 'gemini' && c.llm.apiKey !== '' && c.search.geminiModels.length > 0;
}
export function isSttConfigured(c: Config): boolean {
  if (c.stt.provider === 'azure') return c.stt.azureKey !== '' && c.stt.azureRegion !== '';
  if (c.stt.provider === 'openai') return c.stt.openaiKey !== '' && c.stt.openaiModel !== '';
  if (c.stt.provider === 'gemini') return c.llm.provider === 'gemini' && c.llm.apiKey !== '' && c.stt.geminiModels.length > 0;
  return false;
}
export function isTtsConfigured(c: Config): boolean {
  if (c.tts.provider === 'gemini') return c.llm.provider === 'gemini' && c.llm.apiKey !== '' && c.tts.geminiModel !== '';
  return c.tts.provider === 'azure' && c.tts.azureKey !== '' && c.tts.azureRegion !== '';
}

export function isLiveConfigured(c: Config): boolean {
  return c.live.enabled && c.llm.provider === 'gemini' && c.llm.apiKey !== '' && c.live.model !== '';
}
