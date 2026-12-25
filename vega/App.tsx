import React, {useEffect, useRef, useState} from 'react';
import {BackHandler, Linking, Pressable, StyleSheet, Text, View} from 'react-native';
import {WebView} from '@amazon-devices/webview';
import AsyncStorage from '@amazon-devices/react-native-async-storage__async-storage';
import {
  useHideSplashScreenCallback,
  usePreventHideSplashScreen,
} from '@amazon-devices/react-native-kepler';
import {allowGameNavigation, GameInvite, gameInvite} from './gameInvite';
import {NativeAudio} from './NativeAudio';
import {StoreSupport} from './StoreSupport';
import PleazyngPrivateNetwork from '@amazon-devices/pleazyngprivatenetwork';

const PRIVATE_PROFILE_KEY = 'pleazyng.private-connections.v1';

export function App() {
  usePreventHideSplashScreen();
  const hideSplash = useHideSplashScreenCallback();
  const [invite, setInvite] = useState<GameInvite>();
  const [audio, setAudio] = useState(false);
  const positions = useRef(new Map<string, number>());
  const homeWebView = useRef<WebView>(null);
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
          ref={homeWebView}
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
            try {
              const request = JSON.parse(message);
              if (request?.type === 'openExternal' && typeof request.url === 'string') {
                try {
                  const url = new URL(request.url);
                  if (url.protocol === 'https:') void Linking.openURL(url.href);
                } catch {
                  setError('The approval link is invalid. Check the connection details.');
                }
                return;
              }
              if (request?.type === 'privateNetwork' && typeof request.id === 'string' && request.request) {
                void PleazyngPrivateNetwork.request(JSON.stringify(request.request)).then(
                  result => {
                    const detail = JSON.stringify({id: request.id, result});
                    homeWebView.current?.injectJavaScript(
                      `window.dispatchEvent(new CustomEvent('pleazyng-private-result',{detail:${detail}}));true;`,
                    );
                  },
                  () => {
                    const detail = JSON.stringify({id: request.id, error: true});
                    homeWebView.current?.injectJavaScript(
                      `window.dispatchEvent(new CustomEvent('pleazyng-private-result',{detail:${detail}}));true;`,
                    );
                  },
                );
                return;
              }
              if (request?.type === 'privateStore' && typeof request.id === 'string' && request.request) {
                void (async () => {
                  const operation = request.request.op;
                  if (operation === 'get') {
                    const envelope = await AsyncStorage.getItem(PRIVATE_PROFILE_KEY);
                    return envelope ? await PleazyngPrivateNetwork.open(envelope) : null;
                  }
                  if (operation === 'set' && typeof request.request.value === 'string') {
                    const envelope = await PleazyngPrivateNetwork.seal(request.request.value);
                    await AsyncStorage.setItem(PRIVATE_PROFILE_KEY, envelope);
                    return 'saved';
                  }
                  if (operation === 'remove') {
                    await AsyncStorage.removeItem(PRIVATE_PROFILE_KEY);
                    return 'removed';
                  }
                  throw new Error('Unsupported private profile operation.');
                })().then(
                  result => {
                    const detail = JSON.stringify({id: request.id, result});
                    homeWebView.current?.injectJavaScript(
                      `window.dispatchEvent(new CustomEvent('pleazyng-private-result',{detail:${detail}}));true;`,
                    );
                  },
                  () => {
                    const detail = JSON.stringify({id: request.id, error: true});
                    homeWebView.current?.injectJavaScript(
                      `window.dispatchEvent(new CustomEvent('pleazyng-private-result',{detail:${detail}}));true;`,
                    );
                  },
                );
                return;
              }
            } catch {
              // Existing audio and invitation messages are intentionally plain text.
            }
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
