import { ServiceError } from '../../errors.js';
import type { LlmProvider, LlmRequest, LlmResponse } from './types.js';

/**
 * Extra rules for the backup model (open models slip into Modern Standard
 * Arabic and invent jokes more often than Gemini; probe of 2026-11-16).
 */
export const BACKUP_DARIJA_RULES = `

## Extra rules (important)
- When the reply language is darija, write ONLY spoken Moroccan Darija. You tend to slip into Modern Standard Arabic: don't. Never use words like: خذ، عميق، حظ موفق، أخويا، ناطحات السحاب، هل، الآن، كثيرا، جيد، لماذا، ماذا، أريد.
- Prefer short everyday words (دابا، بزاف، واخا، مزيان، زوين، شنو، علاش، بغيت، ديال).
- Jokes: only short, simple Moroccan jokes that really make sense; if you have none, say a light funny line instead.
- Never say you are in a phone or an app.`;

/**
 * Main brain with a fast backup (roadmap: Groq when Gemini is busy).
 * - The primary (Gemini chain) answers normally.
 * - If it fails (429 / 5xx / timeout…), the backup answers at once.
 * - If it is still silent after `backupAfterMs`, the backup starts in
 *   parallel and the first good answer wins (the slow one is ignored).
 * - Requests with a camera photo stay on the primary only (the backup model
 *   is text-only); the backup is used for them only if the primary fails.
 */
export class BackupLlm implements LlmProvider {
  readonly name: string;
  constructor(
    private readonly primary: LlmProvider,
    private readonly backup: LlmProvider,
    private readonly opts: { backupAfterMs: number; maxTokens?: number; onUse?: (who: 'primary' | 'backup', ms: number) => void },
  ) {
    this.name = primary.name;
  }

  /** Who answered the last request (diagnostics). */
  lastBy: 'primary' | 'backup' | '' = '';

  private backupReq(req: LlmRequest): LlmRequest {
    // Groq's free tier counts max_tokens against 8K tokens/minute up front:
    // Gemini's 4096 (thinking budget) would block the next minute.
    const cap = this.opts.maxTokens ?? 700;
    return { ...req, system: req.system + BACKUP_DARIJA_RULES, maxTokens: Math.min(req.maxTokens, cap) };
  }

  complete(req: LlmRequest): Promise<LlmResponse> {
    const hasImage = req.messages.some((m) => m.content.some((b) => b.type === 'image'));
    const t0 = Date.now();
    return new Promise<LlmResponse>((resolve, reject) => {
      let done = false;
      let backupStarted = false;
      let primaryErr: unknown;
      let backupErr: unknown;
      let primaryDone = false;
      let backupDone = false;
      let timer: ReturnType<typeof setTimeout> | undefined;

      const finish = (who: 'primary' | 'backup', res: LlmResponse) => {
        if (done) return;
        done = true;
        clearTimeout(timer);
        this.lastBy = who;
        this.opts.onUse?.(who, Date.now() - t0);
        resolve(res);
      };
      const maybeFail = () => {
        if (done) return;
        if (primaryDone && (!backupStarted || backupDone)) {
          done = true;
          clearTimeout(timer);
          // The primary's error is the more meaningful one (auth, bad request…).
          reject(primaryErr ?? backupErr ?? new ServiceError('upstream_error', 'LLM unavailable', 502));
        }
      };
      const startBackup = () => {
        if (done || backupStarted) return;
        backupStarted = true;
        this.backup.complete(this.backupReq(req)).then(
          (res) => finish('backup', res),
          (err: unknown) => {
            backupDone = true;
            backupErr = err;
            // Status only (no user content): shows quota problems in the logs.
            console.error(`[llm.backup] failed: ${err instanceof Error ? err.message : String(err)}`);
            maybeFail();
          },
        );
      };

      this.primary.complete(req).then(
        (res) => finish('primary', res),
        (err: unknown) => {
          primaryDone = true;
          primaryErr = err;
          // A request the provider rejected as invalid would fail on the backup too,
          // but an auth/quota problem on Gemini is exactly when the backup helps.
          if (!backupStarted) startBackup();
          maybeFail();
        },
      );
      if (!hasImage && this.opts.backupAfterMs > 0) {
        timer = setTimeout(startBackup, this.opts.backupAfterMs);
      }
    });
  }
}
