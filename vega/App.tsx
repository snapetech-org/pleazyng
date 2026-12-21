import React, {useEffect, useRef, useState} from 'react';
import {BackHandler, Pressable, StyleSheet, Text, View} from 'react-native';
import {WebView} from '@amazon-devices/webview';
import {
  useHideSplashScreenCallback,
  usePreventHideSplashScreen,
} from '@amazon-devices/react-native-kepler';
import {allowGameNavigation, GameInvite, gameInvite} from './gameInvite';
import {NativeAudio} from './NativeAudio';
import {StoreSupport} from './StoreSupport';

export function App() {
  usePreventHideSplashScreen();
  const hideSplash = useHideSplashScreenCallback();
  const [invite, setInvite] = useState<GameInvite>();
  const [audio, setAudio] = useState(false);
  const positions = useRef(new Map<string, number>());
  const [error, setError] = useState('');
  function exitGame() {
    setInvite(undefined);
    setError('');
  }
  useEffect(() => {
    if (!invite && !audio) return;
    const listener = BackHandler.addEventListener('hardwareBackPress', () => {
      if (audio) setAudio(false);
      else exitGame();
      return true;
    });
    return () => listener.remove();
  }, [audio, invite]);
  if (audio) return <NativeAudio positions={positions.current} onBack={() => setAudio(false)} />;
  return (
    <View style={styles.screen}>
      {(invite || error) && (
        <View style={styles.toolbar}>
          {invite && (
            <Pressable accessibilityRole="button" onPress={exitGame} style={styles.button}>
              <Text style={styles.text}>Back to Pleazyng</Text>
            </Pressable>
          )}
          <Text accessibilityLiveRegion="polite" style={styles.text}>{error || invite?.title}</Text>
        </View>
      )}
      {!invite && <StoreSupport />}
      {invite ? (
        <WebView
          key="game"
          style={styles.screen}
          source={{uri: invite.url}}
          javaScriptEnabled
          hasTVPreferredFocus
          allowSystemKeyEvents
          allowsDefaultMediaControl
          mediaPlaybackRequiresUserAction={false}
          onShouldStartLoadWithRequest={request => allowGameNavigation(invite.origin, request.url)}
          onCloseWindow={exitGame}
          onError={() => setError('The game player could not load. Check the host and invitation.')}
        />
      ) : (
        <WebView
          key="home"
          style={styles.screen}
          source={{uri: 'file:///pkg/assets/index.html'}}
          javaScriptEnabled
          hasTVPreferredFocus
          // The home page has no JavaScript Back handler. Let Vega's native
          // BackHandler receive Back so its default action can exit the app.
          allowSystemKeyEvents={false}
          allowsDefaultMediaControl
          mediaPlaybackRequiresUserAction={false}
          onLoadEnd={hideSplash}
          onShouldStartLoadWithRequest={request => request.url === 'file:///pkg/assets/index.html'}
          onMessage={event => {
            const message = event.nativeEvent.data;
            if (message === 'nativeAudio') {
              setError('');
              setAudio(true);
              return;
            }
            const next = gameInvite(message);
            setError(next ? '' : 'Enter a valid HTTPS game invitation.');
            if (next) setInvite(next);
          }}
        />
      )}
    </View>
  );
}

const styles = StyleSheet.create({
  screen: {flex: 1, backgroundColor: '#111419'},
  toolbar: {flexDirection: 'row', alignItems: 'center', padding: 14, gap: 16, backgroundColor: '#20242e'},
  button: {backgroundColor: '#41516a', borderRadius: 6, padding: 8},
  text: {color: '#f2f5fa', fontSize: 22},
});
