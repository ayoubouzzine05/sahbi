/** Provider-neutral conversation model used by the brain. */
export type Block =
  | { type: 'text'; text: string }
  /** A camera photo from the app (base64, no data: prefix). */
  | { type: 'image'; mime: 'image/jpeg' | 'image/png'; data: string }
  /** `signature`: opaque provider data that must be echoed back (Gemini thought signatures). */
  | { type: 'tool_use'; id: string; name: string; input: Record<string, unknown>; signature?: string }
  | { type: 'tool_result'; tool_use_id: string; content: string; is_error?: boolean };

export interface LlmMessage {
  role: 'user' | 'assistant';
  content: Block[];
}

export interface ToolDef {
  name: string;
  description: string;
  /** JSON Schema object */
  input_schema: Record<string, unknown>;
}

export interface LlmRequest {
  system: string;
  messages: LlmMessage[];
  tools: ToolDef[];
  maxTokens: number;
  /** 'smart' = best Darija (slower model first), 'fast' = quickest chain. Providers may ignore it. */
  prefer?: 'smart' | 'fast';
}

export interface LlmResponse {
  content: Block[];
  stopReason: 'end' | 'tool_use' | 'max_tokens' | 'other';
}

export interface LlmProvider {
  readonly name: string;
  complete(req: LlmRequest): Promise<LlmResponse>;
}
