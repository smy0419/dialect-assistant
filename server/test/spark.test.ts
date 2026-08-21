import { describe, expect, it } from 'vitest';
import { parseModelJson } from '../src/providers/spark';

describe('Spark JSON response', () => {
  it('parses strict and fenced JSON', () => {
    expect(
      parseModelJson('```json\n{"mandarin_text":"你在做什么？","uncertain":false,"uncertainty_reason":null}\n```'),
    ).toMatchObject({ mandarinText: '你在做什么？', uncertain: false });
  });

  it('rejects missing text', () => {
    expect(() => parseModelJson('{"uncertain":true}')).toThrow();
  });
});

