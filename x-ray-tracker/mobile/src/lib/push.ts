import * as Device from 'expo-device';
import * as Notifications from 'expo-notifications';
import { Platform } from 'react-native';
import { api } from '../api/client';
import { EAS_PROJECT_ID } from '../config';

if (Platform.OS !== 'web') Notifications.setNotificationHandler({
  handleNotification: async () => ({
    shouldShowBanner: true,
    shouldShowList: true,
    shouldPlaySound: true,
    shouldSetBadge: false,
  }),
});

/**
 * Registers the device with the backend and, when possible, its Expo push token.
 * Push needs a physical device and a development/production build (not Expo Go) with an EAS projectId.
 * Never throws: the app works without notifications.
 */
export async function registerDeviceAndPush(): Promise<void> {
  let token: string | null = null;
  try {
    if (Platform.OS === 'android') {
      await Notifications.setNotificationChannelAsync('monitor', {
        name: 'تنبيهات المراقبة',
        importance: Notifications.AndroidImportance.HIGH,
      });
    }
    if (Device.isDevice && Platform.OS !== 'web') {
      const { status: existing } = await Notifications.getPermissionsAsync();
      const status = existing === 'granted' ? existing : (await Notifications.requestPermissionsAsync()).status;
      if (status === 'granted') {
        token = (await Notifications.getExpoPushTokenAsync(EAS_PROJECT_ID ? { projectId: EAS_PROJECT_ID } : undefined)).data;
      }
    }
  } catch (e) {
    console.warn('[push] not available:', (e as Error).message);
  }
  try {
    await api.registerDevice(token, Platform.OS);
  } catch (e) {
    console.warn('[device] register failed:', (e as Error).message);
  }
}
