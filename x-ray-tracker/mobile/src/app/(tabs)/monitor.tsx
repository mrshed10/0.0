import { router, useFocusEffect } from 'expo-router';
import { useCallback, useState } from 'react';
import { Alert, FlatList, Keyboard, Modal, Pressable, RefreshControl, StyleSheet, Text, View } from 'react-native';
import { api, errorMessage } from '../../api/client';
import type { MonitorEntry } from '../../api/types';
import { Button, Empty, ErrorBox, Field, styles as ui, UserRow } from '../../components/ui';
import { timeAgo } from '../../lib/format';
import { colors, radius, space } from '../../theme';

export default function MonitorScreen() {
  const [items, setItems] = useState<MonitorEntry[]>([]);
  const [max, setMax] = useState(5);
  const [refreshing, setRefreshing] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [adding, setAdding] = useState(false);
  const [newUser, setNewUser] = useState('');
  const [saving, setSaving] = useState(false);
  const [addError, setAddError] = useState<string | null>(null);

  const [loading, setLoading] = useState(true);

  const load = useCallback(async (pulled = false) => {
    if (pulled) setRefreshing(true);
    try {
      const r = await api.listMonitors();
      setItems(r.monitors);
      setMax(r.max);
      setError(null);
    } catch (e) {
      setError(errorMessage(e));
    } finally {
      setRefreshing(false);
      setLoading(false);
    }
  }, []);

  useFocusEffect(useCallback(() => { load(); }, [load]));

  const add = async () => {
    const u = newUser.trim().replace(/^@/, '');
    if (!u) return;
    Keyboard.dismiss();
    setSaving(true);
    setAddError(null);
    try {
      await api.addMonitor(u);
      setAdding(false);
      setNewUser('');
      load();
    } catch (e) {
      setAddError(errorMessage(e));
    } finally {
      setSaving(false);
    }
  };

  const remove = (username: string) =>
    Alert.alert('إيقاف المراقبة', `إيقاف مراقبة @${username}؟`, [
      { text: 'إلغاء', style: 'cancel' },
      { text: 'إيقاف', style: 'destructive', onPress: async () => { await api.removeMonitor(username).catch(() => {}); load(); } },
    ]);

  return (
    <View style={{ flex: 1 }}>
      <FlatList
        data={items}
        keyExtractor={(m) => m.username}
        contentContainerStyle={ui.screen}
        refreshControl={<RefreshControl refreshing={refreshing} onRefresh={() => load(true)} />}
        ListHeaderComponent={
          <View style={{ gap: space.sm }}>
            <ErrorBox message={error} />
            <Text style={ui.muted}>يُفحص كل حساب كل ساعة، وتصلك إشعارات فورية عند أي تغيير. ({items.length}/{max})</Text>
          </View>
        }
        ItemSeparatorComponent={() => <View style={{ height: space.sm }} />}
        renderItem={({ item }) => (
          <Pressable onPress={() => router.push(`/monitor/${item.username}`)} onLongPress={() => remove(item.username)} style={s.row}>
            <View style={{ flex: 1 }}>
              <UserRow
                user={item.profile ?? { name: item.username, username: item.username, avatarUrl: null }}
                subtitle={`آخر فحص: ${timeAgo(item.lastCheckedAt)}`}
              />
            </View>
            {item.unseenEvents > 0 ? (
              <View style={s.badge}><Text style={s.badgeTxt}>{item.unseenEvents}</Text></View>
            ) : null}
            <Text style={{ color: colors.muted, fontSize: 18 }}>‹</Text>
          </Pressable>
        )}
        ListEmptyComponent={!loading ? <Empty icon="📡" text="لا تراقب أي حساب بعد. اضغط + لإضافة حساب." /> : undefined}
        ListFooterComponent={items.length ? <Text style={[ui.muted, { textAlign: 'center', marginTop: space.md }]}>اضغط مطولاً على حساب لإيقاف مراقبته</Text> : undefined}
      />

      <Pressable style={s.fab} onPress={() => { setAddError(null); setAdding(true); }} accessibilityLabel="إضافة حساب">
        <Text style={s.fabTxt}>+</Text>
      </Pressable>

      <Modal visible={adding} transparent animationType="fade" onRequestClose={() => setAdding(false)}>
        <Pressable style={s.backdrop} onPress={() => setAdding(false)}>
          <Pressable style={s.sheet} onPress={() => {}}>
            <Text style={[ui.cardTitle, { fontSize: 18 }]}>مراقبة حساب جديد</Text>
            <Field prefix="@" placeholder="username" value={newUser} onChangeText={setNewUser} autoFocus onSubmitEditing={add} />
            <ErrorBox message={addError} />
            <Button title="بدء المراقبة" onPress={add} loading={saving} />
            <Button title="إلغاء" variant="ghost" onPress={() => setAdding(false)} />
          </Pressable>
        </Pressable>
      </Modal>
    </View>
  );
}

const s = StyleSheet.create({
  row: { flexDirection: 'row', alignItems: 'center', gap: space.md, backgroundColor: colors.card, padding: space.lg, borderRadius: radius.lg, borderWidth: 1, borderColor: colors.border },
  badge: { minWidth: 24, height: 24, borderRadius: 12, backgroundColor: colors.danger, alignItems: 'center', justifyContent: 'center', paddingHorizontal: 6 },
  badgeTxt: { color: '#fff', fontWeight: '800', fontSize: 12 },
  fab: { position: 'absolute', bottom: 24, end: 24, width: 60, height: 60, borderRadius: 30, backgroundColor: colors.primary, alignItems: 'center', justifyContent: 'center', elevation: 6, shadowColor: '#000', shadowOpacity: 0.2, shadowRadius: 8, shadowOffset: { width: 0, height: 4 } },
  fabTxt: { color: '#fff', fontSize: 32, fontWeight: '300', marginTop: -2 },
  backdrop: { flex: 1, backgroundColor: 'rgba(15,23,42,0.45)', justifyContent: 'center', padding: space.xl },
  sheet: { backgroundColor: colors.card, borderRadius: radius.lg, padding: space.xl, gap: space.md },
});
