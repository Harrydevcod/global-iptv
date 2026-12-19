import { useMemo, useState } from 'react';
import { XtreamClient, type Channel, type XtreamAccount } from './core/xtream';
import { loadAccount, loadSettings, saveAccount, saveSettings, type Settings } from './core/storage';
import { wrapUrl } from './platform/platform';
import { Login } from './screens/Login';
import { Browse } from './screens/Browse';
import { PlayerScreen } from './screens/Player';
import { SettingsScreen } from './screens/Settings';

type Screen = 'browse' | 'player' | 'settings';

export function App() {
  const [account, setAccount] = useState<XtreamAccount | null>(loadAccount);
  const [client, setClient] = useState<XtreamClient | null>(() => {
    const a = loadAccount();
    try {
      return a ? new XtreamClient(a, undefined, wrapUrl) : null;
    } catch {
      return null;
    }
  });
  const [settings, setSettingsState] = useState<Settings>(loadSettings);
  const [screen, setScreen] = useState<Screen>('browse');
  const [playlist, setPlaylist] = useState<{ channels: Channel[]; index: number } | null>(null);
  const initial = useMemo(() => ({ category: settings.lastCategory, channel: settings.lastChannel }), [client]);

  function setSettings(s: Settings) {
    setSettingsState(s);
    saveSettings(s);
  }

  if (!account || !client) {
    return (
      <Login
        initial={account}
        onLogin={(a, c) => {
          saveAccount(a);
          setAccount(a);
          setClient(c);
          setScreen('browse');
        }}
      />
    );
  }

  return (
    <>
      <div style={{ display: screen === 'browse' ? 'block' : 'none', width: '100%', height: '100%' }}>
        <Browse
          key={account.username + account.server}
          client={client}
          active={screen === 'browse'}
          initialCategory={initial.category}
          initialChannel={initial.channel}
          onSettings={() => setScreen('settings')}
          onPlay={(channels, index, categoryId) => {
            setSettings({ ...settings, lastCategory: categoryId, lastChannel: channels[index].id });
            setPlaylist({ channels, index });
            setScreen('player');
          }}
        />
      </div>
      {screen === 'player' && playlist && (
        <PlayerScreen
          client={client}
          channels={playlist.channels}
          index={playlist.index}
          format={settings.format}
          engine={settings.engine}
          onIndex={(i) => {
            const id = playlist.channels[i]?.id;
            if (id && id !== settings.lastChannel) setSettings({ ...settings, lastChannel: id });
          }}
          onClose={() => setScreen('browse')}
        />
      )}
      {screen === 'settings' && (
        <SettingsScreen
          settings={settings}
          account={account}
          onChange={setSettings}
          onClose={() => setScreen('browse')}
          onLogout={() => {
            saveAccount(null);
            setClient(null);
            setScreen('browse');
          }}
        />
      )}
    </>
  );
}
