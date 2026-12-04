import AsyncStorage from '@react-native-async-storage/async-storage';

const KEY = 'xray.deviceId';
let cached: string | null = null;

/** Anonymous install id. Identifies the device for points & monitors (no account needed in the MVP). */
export async function getDeviceId(): Promise<string> {
  if (cached) return cached;
  let id = await AsyncStorage.getItem(KEY);
  if (!id) {
    const rand = () => Math.random().toString(36).slice(2, 10);
    id = `d_${Date.now().toString(36)}_${rand()}${rand()}`;
    await AsyncStorage.setItem(KEY, id);
  }
  cached = id;
  return id;
}
