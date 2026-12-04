import { useState } from 'react';
import { ActivityIndicator, FlatList, Keyboard, Linking, Pressable, StyleSheet, Switch, Text, View } from 'react-native';
import { api, errorMessage } from '../../api/client';
import type { XTweet } from '../../api/types';
import { DateTimeField } from '../../components/DateTimeField';
import { Button, Card, Empty, ErrorBox, Field, Segmented, styles as ui } from '../../components/ui';
import { formatDateTime } from '../../lib/format';
import { colors, radius, space } from '../../theme';

type Sort = 'newest' | 'oldest';

function HourStepper({ label, value, onChange }: { label: string; value: number; onChange: (h: number) => void }) {
  const step = (d: number) => onChange((value + d + 24) % 24);
  return (
    <View style={s.stepper}>
      <Text style={ui.muted}>{label}</Text>
      <View style={s.stepperRow}>
        <Pressable onPress={() => step(-1)} hitSlop={8} style={s.stepBtn}><Text style={s.stepTxt}>−</Text></Pressable>
        <Text style={s.hour}>{String(value).padStart(2, '0')}:00</Text>
        <Pressable onPress={() => step(1)} hitSlop={8} style={s.stepBtn}><Text style={s.stepTxt}>+</Text></Pressable>
      </View>
    </View>
  );
}

export default function InspectorScreen() {
  const [username, setUsername] = useState('');
  const [keyword, setKeyword] = useState('');
  const [since, setSince] = useState<Date | null>(null);
  const [until, setUntil] = useState<Date | null>(null);
  const [hourOn, setHourOn] = useState(false);
  const [hourFrom, setHourFrom] = useState(9);
  const [hourTo, setHourTo] = useState(17);
  const [sort, setSort] = useState<Sort>('newest');

  const [tweets, setTweets] = useState<XTweet[]>([]);
  const [cursor, setCursor] = useState<string | null>(null);
  const [searched, setSearched] = useState(false);
  const [loading, setLoading] = useState(false);
  const [loadingMore, setLoadingMore] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const params = () => ({
    username: username.trim().replace(/^@/, ''),
    q: keyword.trim() || undefined,
    since: since?.toISOString(),
    until: until?.toISOString(),
    hourFrom: hourOn ? hourFrom : undefined,
    hourTo: hourOn ? hourTo : undefined,
    tz: -new Date().getTimezoneOffset(),
    sort,
  });

  const search = async () => {
    const p = params();
    if (!p.username) return setError('اكتب معرّف الحساب');
    if (since && until && since > until) return setError('تاريخ البداية بعد تاريخ النهاية');
    Keyboard.dismiss();
    setLoading(true);
    setError(null);
    try {
      const r = await api.inspectTweets(p);
      setTweets(r.tweets);
      setCursor(r.nextCursor);
      setSearched(true);
    } catch (e) {
      setError(errorMessage(e));
    } finally {
      setLoading(false);
    }
  };

  const loadMore = async () => {
    if (!cursor || loadingMore || loading) return;
    setLoadingMore(true);
    try {
      const r = await api.inspectTweets({ ...params(), cursor });
      setTweets((prev) => {
        const seen = new Set(prev.map((t) => t.id));
        return [...prev, ...r.tweets.filter((t) => !seen.has(t.id))];
      });
      setCursor(r.nextCursor);
    } catch (e) {
      setError(errorMessage(e));
    } finally {
      setLoadingMore(false);
    }
  };

  const header = (
    <View style={{ gap: space.md, marginBottom: space.md }}>
      <Field prefix="@" placeholder="username" value={username} onChangeText={setUsername} />
      <Field placeholder="🔎 كلمة أو عبارة (اختياري)" value={keyword} onChangeText={setKeyword} />
      <View style={{ flexDirection: 'row', gap: space.sm }}>
        <DateTimeField label="من تاريخ" value={since} onChange={setSince} />
        <DateTimeField label="إلى تاريخ" value={until} onChange={setUntil} />
      </View>
      <Card style={{ padding: space.md, gap: space.sm }}>
        <View style={{ flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center' }}>
          <Text style={ui.body}>تحديد الساعة الدقيقة</Text>
          <Switch value={hourOn} onValueChange={setHourOn} />
        </View>
        {hourOn ? (
          <View style={{ flexDirection: 'row', gap: space.md }}>
            <HourStepper label="من الساعة" value={hourFrom} onChange={setHourFrom} />
            <HourStepper label="إلى الساعة" value={hourTo} onChange={setHourTo} />
          </View>
        ) : null}
      </Card>
      <Segmented<Sort>
        value={sort}
        onChange={setSort}
        options={[
          { value: 'newest', label: 'من الأحدث' },
          { value: 'oldest', label: 'من الأقدم (أول تغريدة)' },
        ]}
      />
      <Button title="بحث" onPress={search} loading={loading} />
      <ErrorBox message={error} />
      {searched && !loading ? <Text style={ui.muted}>{tweets.length ? `${tweets.length} تغريدة${cursor ? '+' : ''}` : ''}</Text> : null}
    </View>
  );

  return (
    <FlatList
      data={tweets}
      keyExtractor={(t) => t.id}
      contentContainerStyle={ui.screen}
      keyboardShouldPersistTaps="handled"
      ListHeaderComponent={header}
      ItemSeparatorComponent={() => <View style={{ height: space.sm }} />}
      renderItem={({ item }) => (
        <Pressable onPress={() => Linking.openURL(item.url)} style={s.tweet}>
          <Text style={s.time}>🕒 {formatDateTime(item.createdAt)}</Text>
          <Text style={ui.body} selectable>{item.text}</Text>
          <Text style={ui.muted}>❤️ {item.likeCount}   🔁 {item.retweetCount}   💬 {item.replyCount}</Text>
        </Pressable>
      )}
      onEndReached={loadMore}
      onEndReachedThreshold={0.4}
      ListEmptyComponent={
        searched && !loading ? <Empty icon="🕳️" text="لا توجد تغريدات مطابقة للفلاتر" /> : !loading ? <Empty icon="🕰️" text="ابحث في تغريدات أي حساب عام بالكلمة والتاريخ والساعة" /> : undefined
      }
      ListFooterComponent={loadingMore ? <ActivityIndicator style={{ margin: space.lg }} /> : undefined}
    />
  );
}

const s = StyleSheet.create({
  tweet: { backgroundColor: colors.card, borderRadius: radius.lg, padding: space.lg, gap: space.sm, borderWidth: 1, borderColor: colors.border },
  time: { color: colors.primaryDark, fontWeight: '700', fontSize: 13, textAlign: 'left' },
  stepper: { flex: 1, gap: 4 },
  stepperRow: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', borderWidth: 1, borderColor: colors.border, borderRadius: radius.md, padding: 6 },
  stepBtn: { width: 32, height: 32, borderRadius: 16, backgroundColor: colors.bg, alignItems: 'center', justifyContent: 'center' },
  stepTxt: { fontSize: 20, fontWeight: '700', color: colors.text },
  hour: { fontSize: 16, fontWeight: '700', color: colors.text },
});
