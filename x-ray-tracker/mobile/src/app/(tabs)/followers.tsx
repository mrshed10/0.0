import { useState } from 'react';
import { Keyboard, ScrollView, Text, View } from 'react-native';
import { api, errorMessage } from '../../api/client';
import type { FakeReason, FollowerAuditResult } from '../../api/types';
import { DonutChart } from '../../components/DonutChart';
import { Button, Card, Empty, ErrorBox, Field, InfoRow, styles, UserRow } from '../../components/ui';
import { compact } from '../../lib/format';
import { colors } from '../../theme';

const REASONS: Record<FakeReason, string> = {
  defaultAvatar: 'بدون صورة شخصية',
  newAccount: 'حساب حديث جداً',
  noTweets: 'بدون أي تغريدات',
  badFollowRatio: 'يتابع الآلاف ولا يتابعه أحد',
  emptyBio: 'بدون نبذة',
  digitHeavyHandle: 'معرّف عشوائي بالأرقام',
};

export default function FollowersScreen() {
  const [username, setUsername] = useState('');
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [result, setResult] = useState<FollowerAuditResult | null>(null);

  const run = async () => {
    const u = username.trim().replace(/^@/, '');
    if (!u) return setError('اكتب معرّف الحساب');
    Keyboard.dismiss();
    setLoading(true);
    setError(null);
    try {
      setResult(await api.auditFollowers(u));
    } catch (e) {
      setError(errorMessage(e));
    } finally {
      setLoading(false);
    }
  };

  const r = result;
  return (
    <ScrollView contentContainerStyle={styles.screen} keyboardShouldPersistTaps="handled">
      <Field prefix="@" placeholder="username" value={username} onChangeText={setUsername} onSubmitEditing={run} returnKeyType="search" />
      <Button title="فحص المتابعين" onPress={run} loading={loading} />
      <ErrorBox message={error} />

      {r ? (
        <>
          <Card>
            <UserRow user={r.account} subtitle={`${compact(r.account.followersCount)} متابِع • يتابع ${compact(r.account.followingCount)}`} size={52} />
          </Card>

          {r.sampleSize === 0 ? (
            <Empty icon="🔒" text="لا يمكن قراءة المتابعين (الحساب محمي أو بلا متابعين)." />
          ) : (
            <Card title="جودة المتابعين">
              <DonutChart
                centerValue={`${r.percentages.real}%`}
                centerLabel="حقيقي"
                data={[
                  { label: 'حقيقي', value: r.counts.real, color: colors.real },
                  { label: 'وهمي / مشبوه', value: r.counts.fake, color: colors.fake },
                  { label: 'غير نشط', value: r.counts.inactive, color: colors.inactive },
                ]}
              />
              <Text style={styles.muted}>تقدير من عيّنة آخر {r.sampleSize} متابِع.</Text>
            </Card>
          )}

          {r.sampleSize > 0 ? (
            <Card title="أسباب التصنيف">
              {(Object.keys(REASONS) as FakeReason[])
                .sort((a, b) => r.reasonCounts[b] - r.reasonCounts[a])
                .map((k) => (
                  <InfoRow key={k} label={REASONS[k]} value={`${r.reasonCounts[k]} (${Math.round((r.reasonCounts[k] / r.sampleSize) * 100)}%)`} />
                ))}
            </Card>
          ) : null}

          {r.flaggedSamples.length ? (
            <Card title="أمثلة على حسابات مشبوهة">
              {r.flaggedSamples.slice(0, 10).map((f) => (
                <View key={f.user.username} style={{ gap: 4 }}>
                  <UserRow user={f.user} size={36} />
                  <Text style={[styles.muted, { fontSize: 12 }]}>{f.reasons.map((x) => REASONS[x]).join(' • ')}</Text>
                </View>
              ))}
            </Card>
          ) : null}
        </>
      ) : !loading && !error ? (
        <Empty icon="🧪" text="أدخل معرّف أي حساب عام لتقدير نسبة المتابعين الحقيقيين مقابل الوهميين" />
      ) : null}
    </ScrollView>
  );
}
