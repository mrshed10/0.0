import { useState } from 'react';
import { Keyboard, Linking, Pressable, ScrollView, Text, View } from 'react-native';
import { api, errorMessage } from '../../api/client';
import type { HashtagAnalysis } from '../../api/types';
import { Button, Card, Empty, ErrorBox, Field, styles, UserRow } from '../../components/ui';
import { formatDateTime, formatShort } from '../../lib/format';
import { colors } from '../../theme';

export default function HashtagScreen() {
  const [tag, setTag] = useState('');
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [result, setResult] = useState<HashtagAnalysis | null>(null);

  const analyze = async () => {
    const clean = tag.trim().replace(/^#+/, '');
    if (!clean) return setError('اكتب اسم الهاشتاق أولاً');
    Keyboard.dismiss();
    setLoading(true);
    setError(null);
    try {
      setResult(await api.analyzeHashtag(clean));
    } catch (e) {
      setError(errorMessage(e));
    } finally {
      setLoading(false);
    }
  };

  return (
    <ScrollView contentContainerStyle={styles.screen} keyboardShouldPersistTaps="handled">
      <Field prefix="#" placeholder="السعودية" value={tag} onChangeText={setTag} onSubmitEditing={analyze} returnKeyType="search" />
      <Button title="تحليل" onPress={analyze} loading={loading} />
      {loading ? <Text style={[styles.muted, { textAlign: 'center' }]}>نبحث في السجل الزمني للوسم... قد يستغرق ذلك عدة ثوانٍ</Text> : null}
      <ErrorBox message={error} />

      {result && !result.launcher ? <Empty icon="🔍" text={`لا توجد تغريدات على #${result.hashtag}`} /> : null}

      {result?.launcher ? (
        <>
          <Card title="🚀 أول من أطلق الهاشتاق">
            <UserRow user={result.launcher.user} size={56} />
            <Text style={styles.body} selectable>{result.launcher.firstTweet.text}</Text>
            <View style={{ backgroundColor: '#F0F9FF', borderRadius: 10, padding: 10 }}>
              <Text style={{ color: colors.primaryDark, fontWeight: '700', textAlign: 'left' }}>
                🕒 {formatDateTime(result.launcher.firstTweet.createdAt)}
              </Text>
            </View>
            <Pressable onPress={() => Linking.openURL(result.launcher!.firstTweet.url)}>
              <Text style={{ color: colors.primary, textAlign: 'left' }}>فتح التغريدة على X ↗</Text>
            </Pressable>
          </Card>

          <Card title={`👥 أول ${result.firstParticipants.length} مغردين تفاعلوا`}>
            {result.firstParticipants.length === 0 ? <Text style={styles.muted}>لم يشارك أحد بعد المطلق.</Text> : null}
            {result.firstParticipants.map((p) => (
              <Pressable key={p.user.id + p.rank} onPress={() => Linking.openURL(p.firstTweet.url)} style={{ flexDirection: 'row', alignItems: 'center', gap: 10 }}>
                <Text style={{ width: 24, fontWeight: '800', color: colors.muted, textAlign: 'center' }}>{p.rank}</Text>
                <View style={{ flex: 1 }}>
                  <UserRow user={p.user} subtitle={formatShort(p.firstTweet.createdAt)} size={40} />
                </View>
              </Pressable>
            ))}
          </Card>
          <Text style={[styles.muted, { fontSize: 11 }]}>
            النتائج مبنية على فهرس البحث في X؛ التغريدات المحذوفة والحسابات المحمية أو الموقوفة لا تظهر.
          </Text>
        </>
      ) : null}

      {!result && !loading && !error ? <Empty icon="#️⃣" text="اكتب أي هاشتاق لمعرفة من أطلقه أولاً وأول من تفاعل معه" /> : null}
    </ScrollView>
  );
}
