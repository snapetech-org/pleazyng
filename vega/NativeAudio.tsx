import React, {useEffect, useRef, useState} from 'react';
import {Pressable, StyleSheet, Text, TextInput, View} from 'react-native';
import {AudioPlayer} from '@amazon-devices/react-native-w3cmedia';

type Props = {onBack: () => void; positions: Map<string, number>};

function formatTime(seconds: number) {
  const minutes = Math.floor(seconds / 60);
  return String(minutes) + ':' + String(Math.floor(seconds % 60)).padStart(2, '0');
}

export function NativeAudio({onBack, positions}: Props) {
  const [address, setAddress] = useState('');
  const [source, setSource] = useState('');
  const [attempt, setAttempt] = useState(0);
  const [status, setStatus] = useState('');
  const [playing, setPlaying] = useState(false);
  const [ready, setReady] = useState(false);
  const [position, setPosition] = useState(0);
  const activePlayer = useRef<AudioPlayer>();
  const retired = useRef(Promise.resolve());

  useEffect(() => {
    if (!source) return;
    const player = new AudioPlayer();
    let alive = true;
    let initialized = false;
    let completed = false;
    const started = retired.current.then(async () => {
      if (!alive) return;
      await player.initialize();
      initialized = true;
      if (!alive) return;
      activePlayer.current = player;
      player.addEventListener('loadedmetadata', () => {
        if (!alive) return;
        const saved = positions.get(source) ?? 0;
        if (saved > 0 && Number.isFinite(player.duration) && player.duration > saved) {
          player.currentTime = saved;
        }
        setReady(true);
        setStatus('');
      });
      player.addEventListener('timeupdate', () => {
        if (!alive) return;
        const value = player.currentTime;
        if (Number.isFinite(value)) setPosition(value);
      });
      player.addEventListener('play', () => {
        if (alive) setPlaying(true);
      });
      player.addEventListener('pause', () => {
        if (alive) setPlaying(false);
      });
      player.addEventListener('ended', () => {
        if (!alive) return;
        completed = true;
        positions.delete(source);
        setPlaying(false);
        setStatus('Finished listening.');
      });
      player.addEventListener('error', () => {
        if (!alive) return;
        setPlaying(false);
        setReady(false);
        setStatus('This audio source could not be played.');
      });
      player.src = source;
      void player.play().catch(() => {
        if (alive) setStatus('This audio source could not be opened.');
      });
    }).catch(() => {
      if (alive) setStatus('This audio source could not be opened.');
    });
    return () => {
      alive = false;
      if (activePlayer.current === player) {
        activePlayer.current = undefined;
        player.pause();
      }
      retired.current = started.then(async () => {
        if (!initialized) return;
        const value = player.currentTime;
        if (!completed && Number.isFinite(value) && value > 0) {
          if (positions.size >= 100) {
            const first = positions.keys().next().value;
            if (first !== undefined) positions.delete(first);
          }
          positions.set(source, value);
        }
        await player.deinitialize();
      }).catch(() => {});
    };
  }, [attempt, positions, source]);

  function open() {
    const url = address.trim();
    if (url.length > 1800 ||
        !/^https:\/\/[a-z0-9.-]+(?::\d{1,5})?\/[^\s#]*\.(mp3|m4a|m4b|aac)(\?[^\s#]*)?$/i.test(url)) {
      setStatus('Enter an HTTPS MP3, M4A, M4B or AAC link.');
      return;
    }
    if (url === source && ready) return;
    setPosition(0);
    setReady(false);
    setPlaying(false);
    setStatus('Opening audio…');
    setSource(url);
    setAttempt(value => value + 1);
  }

  function seek(delta: number) {
    const player = activePlayer.current;
    if (!player || !Number.isFinite(player.duration) || player.duration <= 0) return;
    player.currentTime = Math.max(0, Math.min(player.duration, player.currentTime + delta));
    setPosition(player.currentTime);
  }

  function toggle() {
    const player = activePlayer.current;
    if (!player) return;
    if (playing) player.pause();
    else player.play().catch(() => setStatus('Playback could not resume.'));
  }

  return (
    <View style={styles.page}>
      <AudioButton label="Back to Pleazyng" onPress={onBack} />
      <Text accessibilityRole="header" style={styles.title}>Listen to audio</Text>
      <View style={styles.row}>
        <TextInput
          accessibilityLabel="HTTPS audio link"
          autoCapitalize="none"
          autoCorrect={false}
          maxLength={1800}
          placeholder="https://"
          placeholderTextColor="#aeb4bf"
          value={address}
          onChangeText={setAddress}
          onSubmitEditing={open}
          style={styles.input}
        />
        <AudioButton label="Open audio" onPress={open} preferred />
      </View>
      {ready && (
        <View style={styles.row}>
          <AudioButton label="Back 15 seconds" onPress={() => seek(-15)} />
          <AudioButton label={playing ? 'Pause' : 'Play'} onPress={toggle} />
          <AudioButton label="Forward 30 seconds" onPress={() => seek(30)} />
          <Text style={styles.text}>{formatTime(position)}</Text>
        </View>
      )}
      {!!status && <Text accessibilityLiveRegion="polite" style={styles.text}>{status}</Text>}
    </View>
  );
}

function AudioButton({label, onPress, preferred = false}: {
  label: string;
  onPress: () => void;
  preferred?: boolean;
}) {
  const [focused, setFocused] = useState(false);
  return (
    <Pressable
      accessibilityRole="button"
      onPress={onPress}
      onFocus={() => setFocused(true)}
      onBlur={() => setFocused(false)}
      hasTVPreferredFocus={preferred}
      style={[styles.button, focused && styles.focused]}
    >
      <Text style={styles.text}>{label}</Text>
    </Pressable>
  );
}

const styles = StyleSheet.create({
  page: {flex: 1, padding: 48, gap: 20, alignItems: 'flex-start', backgroundColor: '#111419'},
  row: {width: '100%', flexDirection: 'row', flexWrap: 'wrap', alignItems: 'center', gap: 12},
  button: {backgroundColor: '#41516a', padding: 12, borderRadius: 8, borderWidth: 3, borderColor: 'transparent'},
  focused: {borderColor: '#7cceff', backgroundColor: '#314361'},
  input: {flex: 1, minWidth: 240, backgroundColor: '#262d3a', padding: 12, color: '#fff', fontSize: 24},
  title: {color: '#f2f5fa', fontSize: 36},
  text: {color: '#f2f5fa', fontSize: 22},
});
