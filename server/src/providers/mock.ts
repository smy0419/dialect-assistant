import type { Normalizer, SpeechSynthesizer, TranslationResult } from '../types';

const glossary: Record<string, string> = {
  '中不中': '可以吗',
  '弄啥嘞': '在做什么',
  '可得': '是不是',
};

export class MockNormalizer implements Normalizer {
  async normalize(asrText: string, glossaryVersion: string): Promise<TranslationResult> {
    let text = asrText.trim();
    for (const [dialect, mandarin] of Object.entries(glossary)) {
      text = text.replaceAll(dialect, mandarin);
    }
    if (!text) text = '你好，这是方言助手的模拟普通话结果。';
    return {
      mandarinText: text,
      uncertain: false,
      uncertaintyReason: null,
      normalizationVersion: `mock-${glossaryVersion}`,
    };
  }
}

function createWaveTone(durationMs = 350, frequency = 660): Buffer {
  const sampleRate = 16000;
  const samples = Math.floor((sampleRate * durationMs) / 1000);
  const dataLength = samples * 2;
  const output = Buffer.alloc(44 + dataLength);
  output.write('RIFF', 0);
  output.writeUInt32LE(36 + dataLength, 4);
  output.write('WAVEfmt ', 8);
  output.writeUInt32LE(16, 16);
  output.writeUInt16LE(1, 20);
  output.writeUInt16LE(1, 22);
  output.writeUInt32LE(sampleRate, 24);
  output.writeUInt32LE(sampleRate * 2, 28);
  output.writeUInt16LE(2, 32);
  output.writeUInt16LE(16, 34);
  output.write('data', 36);
  output.writeUInt32LE(dataLength, 40);
  for (let i = 0; i < samples; i += 1) {
    const fade = Math.min(1, i / 200, (samples - i) / 200);
    const value = Math.sin((2 * Math.PI * frequency * i) / sampleRate) * 5000 * fade;
    output.writeInt16LE(Math.round(value), 44 + i * 2);
  }
  return output;
}

export class MockSpeechSynthesizer implements SpeechSynthesizer {
  async synthesize(_text: string): Promise<{ audio: Buffer; contentType: string }> {
    return { audio: createWaveTone(), contentType: 'audio/wav' };
  }
}

