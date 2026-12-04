import { Stack, useLocalSearchParams } from 'expo-router';
import { useCallback, useEffect, useMemo, useState } from 'react';
import { ActivityIndicator, FlatList, Linking, Pressable, RefreshControl, StyleSheet, Text, View } from 'react-native';
import { api, errorMessage } from '../../api/client';
import type { MonitorDetail, MonitorEvent, ProfileField } from '../../api/types';
import { Card, Empty, ErrorBox, InfoRow, Segmented, styles as ui, UserRow } from '../../components/ui';
import { compact, formatDate, formatDateTime, formatShort, timeAgo } from '../../lib/format';
import { colors, radius, space } from '../../theme';

const FIELD: Record<ProfileField, string> = {
  name: 'الاسم', username: 'المعرّف', bio: 'النبذة (Bio)', url: 'الرابط', location: 'الموقع الجغرافي', avatarUrl: 'الصورة الشخصية',
};

type Tab = 'profile' | 'follows';

export default function MonitorDetailScreen() {
  const { username } = useLocalSearchParams<{ username: string }>();
  const [data, setData] = useState<MonitorDetail | null>(null);
  const [events, setEvents] = useState<MonitorEvent[]>([]);
  const [nextBefore, setNextBefore] = useState<string | null>(null);
  const [tab, setTab] = useState<Tab>('profile');
  const [refreshing, setRefreshing] = useState(false);
  const [loadingMore, setLoadingMore] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const [loading, setLoading] = useState(true);

  const load = useCallback(async (pulled = false) => {
    if (pulled) setRefreshing(true);
    try {
      const d = await api.monitorDetail(username);
      setData(d);
      setEvents(d.events);
      setNextBefore(d.nextBefore);
      setError(null);
    } catch (e) {
      setError(errorMessage(e));
    } finally {
      setRefreshing(false);
      setLoading(false);
    }
  }, [username]);

  useEffect(() => { load(); }, [load]);

  const more = async () => {
    if (!nextBefore || loadingMore) return;
    setLoadingMore(true);
    try {
      const d = await api.monitorDetail(username, nextBefore);
      setEvents((p) => [...p, ...d.events]);
      setNextBefore(d.nextBefore);
    } catch {} finally {
      setLoadingMore(false);
    }
  };

  const visible = useMemo(
    () => events.filter((e) => (tab === 'profile' ? e.kind === 'profile_change' : e.kind !== 'profile_change')),
    [events, tab],
  );
  const p = data?.profile;

  const header = (
    <View style={{ gap: space.md, marginBottom: space.md }}>
      <ErrorBox message={error} />
      {p ? (
        <Card>
          <UserRow user={p} size={60} subtitle={`${compact(p.followersCount)} متابِع • يتابع ${compact(p.followingCount)}`} />
          {p.bio ? <Text style={ui.body}>{p.bio}</Text> : null}
          <InfoRow label="📅 تاريخ إنشاء الحساب" value={formatDateTime(p.createdAt)} />
          <InfoRow label="📍 الموقع المسجّل" value={p.location || 'غير محدد'} />
          <InfoRow label="🎂 تاريخ الميلاد" value={p.birthDate ? formatDate(p.birthDate) : 'غير ظاهر للعامة'} />
          {p.url ? (
            <Pressable onPress={() => Linking.openURL(p.url!)}>
              <InfoRow label="🔗 الرابط" value={p.url} />
            </Pressable>
          ) : null}
          <Text style={ui.muted}>آخر فحص: {timeAgo(data?.lastCheckedAt ?? null)}</Text>
        </Card>
      ) : null}
      <Segmented<Tab>
        value={tab}
        onChange={setTab}
        options={[
          { value: 'profile', label: 'تغييرات الملف الشخصي' },
          { value: 'follows', label: 'نشاط المتابعة' },
        ]}
      />
      {tab === 'follows' ? (
        <Text style={[ui.muted, { fontSize: 11 }]}>
          التوقيت هو وقت اكتشاف الحركة (خلال الساعة السابقة)؛ X لا يكشف الوقت الدقيق للمتابعة.
          {data?.followingTruncated ? ` تتم مراقبة أحدث ${data.followingTracked} حساب في قائمة المتابَعين.` : ''}
        </Text>
      ) : null}
    </View>
  );

  return (
    <>
      <Stack.Screen options={{ title: `@${username}` }} />
      <FlatList
        data={visible}
        keyExtractor={(e) => e.id}
        contentContainerStyle={ui.screen}
        ListHeaderComponent={header}
        refreshControl={<RefreshControl refreshing={refreshing} onRefresh={() => load(true)} />}
        ItemSeparatorComponent={() => <View style={{ height: space.sm }} />}
        renderItem={({ item }) => <EventRow e={item} />}
        onEndReached={more}
        onEndReachedThreshold={0.4}
        ListEmptyComponent={
          !loading ? (
            <Empty icon="⏳" text={tab === 'profile' ? 'تم حفظ اللقطة الأولى للحساب؛ أي تغيير على الملف الشخصي سيظهر هنا بعد الفحص التالي' : 'لم يُرصد نشاط متابعة بعد'} />
          ) : undefined
        }
        ListFooterComponent={loadingMore ? <ActivityIndicator style={{ margin: space.lg }} /> : undefined}
      />
    </>
  );
}

function EventRow({ e }: { e: MonitorEvent }) {
  if (e.kind === 'profile_change') {
    return (
      <View style={[s.event, { borderStartColor: colors.change }]}>
        <Text style={s.title}>✏️ تغيّر {FIELD[e.field]}</Text>
        <View style={s.diff}>
          <Text style={s.label}>القديم</Text>
          <Text style={[ui.body, s.old]} selectable>{e.oldValue ?? '— فارغ —'}</Text>
        </View>
        <View style={s.diff}>
          <Text style={s.label}>الجديد</Text>
          <Text style={[ui.body, s.new]} selectable>{e.newValue ?? '— فارغ —'}</Text>
        </View>
        <Text style={ui.muted}>{formatShort(e.detectedAt)}</Text>
      </View>
    );
  }
  const follow = e.kind === 'follow';
  return (
    <Pressable onPress={() => Linking.openURL(`https://x.com/${e.target.username}`)} style={[s.event, { borderStartColor: follow ? colors.follow : colors.unfollow }]}>
      <Text style={[s.title, { color: follow ? colors.follow : colors.unfollow }]}>{follow ? '➕ تابع حساباً جديداً' : '➖ ألغى المتابعة'}</Text>
      <UserRow user={e.target} size={36} />
      <Text style={ui.muted}>{formatShort(e.detectedAt)}</Text>
    </Pressable>
  );
}

const s = StyleSheet.create({
  event: { backgroundColor: colors.card, borderRadius: radius.md, padding: space.md, gap: space.sm, borderWidth: 1, borderColor: colors.border, borderStartWidth: 4 },
  title: { fontWeight: '700', color: colors.text, textAlign: 'left' },
  diff: { gap: 2 },
  label: { fontSize: 11, color: colors.muted, textAlign: 'left' },
  old: { textDecorationLine: 'line-through', color: colors.muted, backgroundColor: '#FEF2F2', borderRadius: 6, padding: 6 },
  new: { backgroundColor: '#F0FDF4', borderRadius: 6, padding: 6 },
});
