import { suite, ok, eq } from './harness';
import {
  buildBasicAuthHeader,
  encodeBase64Utf8,
  normalizeWebDavFileUrl,
  parseWebDavConfig
} from '../entry/src/main/ets/model/SyncProtocol';

suite('webdav sync protocol helpers', () => {
  eq(encodeBase64Utf8('alice:secret123'), 'YWxpY2U6c2VjcmV0MTIz', 'ASCII Base64 encoding');
  eq(buildBasicAuthHeader('治愈用户', '口令456'), `Basic ${encodeBase64Utf8('治愈用户:口令456')}`, 'UTF-8 CJK Basic Auth');

  eq(
    normalizeWebDavFileUrl('https://dav.jianguoyun.com/dav/cozy/'),
    'https://dav.jianguoyun.com/dav/cozy/cozy-space-backup.json',
    'appends default filename to trailing slash URL'
  );
  eq(
    normalizeWebDavFileUrl('https://dav.example.com/cozy-space'),
    'https://dav.example.com/cozy-space/cozy-space-backup.json',
    'appends default filename to folder URL'
  );
  eq(
    normalizeWebDavFileUrl('https://dav.example.com'),
    'https://dav.example.com/cozy-space-backup.json',
    'appends default filename to bare origin URL'
  );
  eq(
    normalizeWebDavFileUrl('https://dav.example.com/cozy/my-custom.json'),
    'https://dav.example.com/cozy/my-custom.json',
    'preserves explicit json file URL'
  );
  eq(normalizeWebDavFileUrl('   '), '', 'returns empty string for blank URL');

  const cfg = parseWebDavConfig(JSON.stringify({
    enabled: true,
    url: ' https://dav.example.com/dav/ ',
    username: ' user1 ',
    password: 'tk_abc',
    autoSync: true,
    lastSyncAt: 1700000000,
    lastStatus: '已同步'
  }));
  ok(cfg.enabled && cfg.autoSync, 'parses enabled and autoSync flags');
  eq(cfg.url, 'https://dav.example.com/dav/', 'trims WebDAV URL');
  eq(cfg.username, 'user1', 'trims username');
  eq(cfg.password, 'tk_abc', 'preserves password');

  const fallback = parseWebDavConfig('{broken_json');
  eq(fallback.enabled, false, 'malformed JSON falls back cleanly');
});
