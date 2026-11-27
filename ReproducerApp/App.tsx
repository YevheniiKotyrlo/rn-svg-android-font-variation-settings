import { useEffect, useState } from 'react';
import { StatusBar, StyleSheet, Text, View } from 'react-native';
import {
  SafeAreaProvider,
  useSafeAreaInsets,
} from 'react-native-safe-area-context';
import Svg, { Text as SvgText } from 'react-native-svg';

function App() {
  return (
    <SafeAreaProvider>
      <StatusBar barStyle="dark-content" backgroundColor="#ffffff" />
      <FontVariations />
    </SafeAreaProvider>
  );
}

// Draws an SVG text with no fontVariationSettings at once, and one with fontVariationSettings="'wdth' 75" two seconds
// later, each with a caption saying it is on screen.
function FontVariations() {
  const safeAreaInsets = useSafeAreaInsets();
  const [showVariation, setShowVariation] = useState(false);

  useEffect(() => {
    const timer = setTimeout(() => setShowVariation(true), 2000);
    return () => clearTimeout(timer);
  }, []);

  return (
    <View style={[styles.screen, { paddingTop: safeAreaInsets.top + 16 }]}>
      <Svg width={300} height={60}>
        <SvgText x={10} y={40} fontSize={32} fill="#000000">
          Variation
        </SvgText>
      </Svg>
      <Text accessible accessibilityLabel="plain text drawn" style={styles.caption}>
        no fontVariationSettings
      </Text>
      {showVariation && (
        <>
          <Svg width={300} height={60}>
            <SvgText
              x={10}
              y={40}
              fontSize={32}
              fill="#000000"
              fontVariationSettings="'wdth' 75"
            >
              Variation
            </SvgText>
          </Svg>
          <Text
            accessible
            accessibilityLabel="variation text drawn"
            style={styles.caption}
          >
            fontVariationSettings="'wdth' 75"
          </Text>
        </>
      )}
    </View>
  );
}

const styles = StyleSheet.create({
  screen: {
    flex: 1,
    alignItems: 'center',
    backgroundColor: '#ffffff',
  },
  caption: {
    fontSize: 12,
    color: '#57606a',
  },
});

export default App;
