import { Expo, ExpoPushMessage } from 'expo-server-sdk';
import { env } from '../config.ts';
import type { Notifier } from '../services/monitor.ts';

export class ExpoNotifier implements Notifier {
  private expo = new Expo(env.expoAccessToken ? { accessToken: env.expoAccessToken } : {});

  async notify(tokens: string[], title: string, body: string, data: Record<string, unknown>) {
    const messages: ExpoPushMessage[] = tokens
      .filter((t) => Expo.isExpoPushToken(t))
      .map((to) => ({ to, title, body, data, sound: 'default' }));
    for (const chunk of this.expo.chunkPushNotifications(messages)) {
      try {
        await this.expo.sendPushNotificationsAsync(chunk);
      } catch (e) {
        console.error('[push] send failed:', (e as Error).message);
      }
    }
  }
}
