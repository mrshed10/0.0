import { Tabs } from 'expo-router/tabs';
import { router } from 'expo-router';
import { Pressable, Text } from 'react-native';
import { PointsBadge } from '../../components/PointsBadge';
import { colors } from '../../theme';

const icon = (glyph: string) => ({ focused }: { focused: boolean }) => (
  <Text style={{ fontSize: 20, opacity: focused ? 1 : 0.5 }}>{glyph}</Text>
);

export default function TabsLayout() {
  return (
    <Tabs
      screenOptions={{
        tabBarActiveTintColor: colors.primary,
        tabBarInactiveTintColor: colors.muted,
        headerStyle: { backgroundColor: colors.card },
        headerTitleStyle: { fontWeight: '700' },
        sceneStyle: { backgroundColor: colors.bg },
        headerRight: () => <PointsBadge />,
        headerLeft: () => (
          <Pressable onPress={() => router.push('/settings')} hitSlop={10} style={{ marginHorizontal: 14 }} accessibilityLabel="الإعدادات">
            <Text style={{ fontSize: 20 }}>⚙️</Text>
          </Pressable>
        ),
      }}
    >
      <Tabs.Screen name="index" options={{ title: 'محلل الهاشتاق', tabBarLabel: 'الهاشتاق', tabBarIcon: icon('#️⃣') }} />
      <Tabs.Screen name="followers" options={{ title: 'فاحص المتابعين', tabBarLabel: 'المتابعون', tabBarIcon: icon('🧪') }} />
      <Tabs.Screen name="inspector" options={{ title: 'المفتش الزمني', tabBarLabel: 'المفتش', tabBarIcon: icon('🕰️') }} />
      <Tabs.Screen name="monitor" options={{ title: 'المراقب الذكي', tabBarLabel: 'المراقب', tabBarIcon: icon('📡') }} />
    </Tabs>
  );
}
