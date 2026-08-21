import type { AppConfig } from '../config';
import type { Normalizer, TranslationResult } from '../types';

const normalizationVersion = 'guangshan-v1';

function parseModelJson(raw: string): TranslationResult {
  const cleaned = raw.trim().replace(/^```(?:json)?\s*/i, '').replace(/\s*```$/, '');
  const parsed = JSON.parse(cleaned) as Record<string, unknown>;
  if (typeof parsed.mandarin_text !== 'string' || !parsed.mandarin_text.trim()) {
    throw new Error('Spark response omitted mandarin_text');
  }
  return {
    mandarinText: parsed.mandarin_text.trim(),
    uncertain: parsed.uncertain === true,
    uncertaintyReason:
      typeof parsed.uncertainty_reason === 'string' && parsed.uncertainty_reason.trim()
        ? parsed.uncertainty_reason.trim()
        : null,
    normalizationVersion,
  };
}

export class SparkNormalizer implements Normalizer {
  constructor(private readonly config: AppConfig) {}

  async normalize(asrText: string, glossaryVersion: string): Promise<TranslationResult> {
    const prompt = [
      '你是河南省信阳市光山县方言到标准普通话的忠实整理器。',
      '只转换表达方式，不增加原话没有的人物、时间、地点、原因或结论。',
      '如果识别文本不足以判断原意，将 uncertain 设为 true 并简短说明。',
      '只返回 JSON，键固定为 mandarin_text、uncertain、uncertainty_reason。',
      `词表版本：${glossaryVersion}。`,
      `识别文本：${asrText}`,
    ].join('\n');
    const response = await fetch('https://spark-api-open.xf-yun.com/v1/chat/completions', {
      method: 'POST',
      headers: {
        authorization: `Bearer ${this.config.XF_SPARK_API_PASSWORD}`,
        'content-type': 'application/json',
      },
      body: JSON.stringify({
        model: this.config.XF_SPARK_MODEL,
        temperature: 0.1,
        max_tokens: 256,
        stream: false,
        messages: [{ role: 'user', content: prompt }],
      }),
      signal: AbortSignal.timeout(10_000),
    });
    if (!response.ok) throw new Error(`Spark request failed with ${response.status}`);
    const body = (await response.json()) as {
      choices?: Array<{ message?: { content?: string } }>;
    };
    const content = body.choices?.[0]?.message?.content;
    if (!content) throw new Error('Spark returned no content');
    return parseModelJson(content);
  }
}

export { parseModelJson };

