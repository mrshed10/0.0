import * as Notifications from 'expo-notifications';
import { router, Stack } from 'expo-router';
import { StatusBar } from 'expo-status-bar';
import { useEffect } from 'react';
import { I18nManager, Platform } from 'react-native';
import { registerDeviceAndPush } from '../lib/push';
import { colors } from '../theme';

// Arabic-first UI. The expo-localization plugin (app.json) forces RTL in native builds;
// this covers Expo Go (takes effect after the first reload).
if (!I18nManager.isRTL) {
  I18nManager.allowRTL(true);
  I18nManager.forceRTL(true);
}

export default function RootLayout() {
  useEffect(() => {
    registerDeviceAndPush();
    if (Platform.OS === 'web') return; // notifications are native-only

    // Tapping a monitor notification opens that account's change log.
    const open = (data: unknown) => {
      const d = data as { screen?: string; username?: string } | undefined;
      if (d?.screen === 'monitor' && d.username) router.push(`/monitor/${d.username}`);
    };
    const last = Notifications.getLastNotificationResponse();
    if (last) open(last.notification.request.content.data);
    const sub = Notifications.addNotificationResponseReceivedListener((r) => open(r.notification.request.content.data));
    return () => sub.remove();
  }, []);

  return (
    <>
      <StatusBar style="dark" />
      <Stack
        screenOptions={{
          headerStyle: { backgroundColor: colors.card },
          headerTitleStyle: { fontWeight: '700' },
          contentStyle: { backgroundColor: colors.bg },
        }}
      >
        <Stack.Screen name="(tabs)" options={{ headerShown: false }} />
        <Stack.Screen name="monitor/[username]" options={{ title: 'سجل التغييرات' }} />
        <Stack.Screen name="settings" options={{ title: 'الإعدادات', presentation: 'modal' }} />
      </Stack>
    </>
  );
}
