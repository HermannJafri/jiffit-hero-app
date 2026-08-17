import { StatusBar } from 'expo-status-bar';
import { StyleSheet, Text, View } from 'react-native';

export const colors = {
  primary: '#803BA3',
  light: '#9B59C4',
  dark: '#5C2A78',
  background: '#F8F4FF',
};

export default function App() {
  return (
    <View style={styles.container}>
      <StatusBar style="light" />
      <Text style={styles.brand}>JIFFIT HERO</Text>
      <Text style={styles.title}>Field app scaffold</Text>
      <Text style={styles.body}>
        Offers, attendance, navigation, start OTP, before/after photos, and completion will be rebuilt
        in Expo from the Flutter hero app specification.
      </Text>
    </View>
  );
}

const styles = StyleSheet.create({
  container: {
    flex: 1,
    backgroundColor: colors.primary,
    alignItems: 'center',
    justifyContent: 'center',
    padding: 32,
  },
  brand: { color: '#fff', letterSpacing: 3, fontWeight: '700', marginBottom: 12 },
  title: { color: '#fff', fontSize: 28, fontWeight: '700', textAlign: 'center' },
  body: { color: '#F3E8FF', marginTop: 16, textAlign: 'center', lineHeight: 22 },
});
