import WebSocket from 'ws';
import type { AppConfig } from '../config';
import type { SpeechSynthesizer } from '../types';
import { createXfyunSignedUrl } from './xfyun-auth';

export class XfyunSpeechSynthesizer implements SpeechSynthesizer {
  constructor(private readonly config: AppConfig) {}

  synthesize(text: string): Promise<{ audio: Buffer; contentType: string }> {
    const url = createXfyunSignedUrl({
      url: 'wss://tts-api.xfyun.cn/v2/tts',
      apiKey: this.config.XF_TTS_API_KEY!,
      apiSecret: this.config.XF_TTS_API_SECRET!,
    });
    return new Promise((resolve, reject) => {
      const chunks: Buffer[] = [];
      const socket = new WebSocket(url, { handshakeTimeout: 5000 });
      const timer = setTimeout(() => {
        socket.terminate();
        reject(new Error('TTS timeout'));
      }, 15_000);
      socket.once('open', () => {
        socket.send(
          JSON.stringify({
            common: { app_id: this.config.XF_TTS_APP_ID },
            business: {
              aue: 'lame',
              auf: 'audio/L16;rate=16000',
              vcn: this.config.XF_TTS_VOICE,
              speed: 50,
              volume: 50,
              pitch: 50,
              tte: 'UTF8',
            },
            data: { status: 2, text: Buffer.from(text, 'utf8').toString('base64') },
          }),
        );
      });
      socket.on('message', (message) => {
        try {
          const frame = JSON.parse(message.toString()) as {
            code: number;
            message?: string;
            data?: { audio?: string; status?: number };
          };
          if (frame.code !== 0) throw new Error(frame.message ?? `TTS error ${frame.code}`);
          if (frame.data?.audio) chunks.push(Buffer.from(frame.data.audio, 'base64'));
          if (frame.data?.status === 2) {
            clearTimeout(timer);
            socket.close(1000);
            resolve({ audio: Buffer.concat(chunks), contentType: 'audio/mpeg' });
          }
        } catch (error) {
          clearTimeout(timer);
          socket.terminate();
          reject(error);
        }
      });
      socket.once('error', (error) => {
        clearTimeout(timer);
        reject(error);
      });
    });
  }
}

