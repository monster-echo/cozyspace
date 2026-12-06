/**
 * 纯 TypeScript WebDAV 同步协议工具：
 * HTTP Basic Auth Base64 编码、目标备份文件 URL 规范化、配置序列化与向后兼容解析。
 * 零原生依赖，可在宿主机直接运行单测。
 */

export interface WebDavConfig {
  enabled: boolean;
  url: string;
  username: string;
  password: string;
  autoSync: boolean;
  lastSyncAt: number;
  lastStatus: string;
}

export const DEFAULT_WEBDAV_FILENAME: string = 'cozy-space-backup.json';

export function defaultWebDavConfig(): WebDavConfig {
  return {
    enabled: false,
    url: '',
    username: '',
    password: '',
    autoSync: false,
    lastSyncAt: 0,
    lastStatus: ''
  };
}

export function parseWebDavConfig(raw: string): WebDavConfig {
  const def: WebDavConfig = defaultWebDavConfig();
  if (!raw || !raw.trim()) {
    return def;
  }
  try {
    const obj = JSON.parse(raw) as Partial<WebDavConfig>;
    return {
      enabled: Boolean(obj.enabled),
      url: typeof obj.url === 'string' ? obj.url.trim() : '',
      username: typeof obj.username === 'string' ? obj.username.trim() : '',
      password: typeof obj.password === 'string' ? obj.password : '',
      autoSync: Boolean(obj.autoSync),
      lastSyncAt: typeof obj.lastSyncAt === 'number' && obj.lastSyncAt > 0 ? obj.lastSyncAt : 0,
      lastStatus: typeof obj.lastStatus === 'string' ? obj.lastStatus : ''
    };
  } catch (_e) {
    return def;
  }
}

/** 规范化用户输入的 WebDAV 同步地址；若传入目录路径则自动补全文件名。 */
export function normalizeWebDavFileUrl(raw: string): string {
  const s: string = (raw || '').trim();
  if (!s) {
    return '';
  }
  if (s.endsWith('/')) {
    return `${s}${DEFAULT_WEBDAV_FILENAME}`;
  }
  const schemeIdx: number = s.indexOf('://');
  const pathStart: number = schemeIdx >= 0 ? s.indexOf('/', schemeIdx + 3) : s.indexOf('/');
  if (pathStart < 0) {
    return `${s}/${DEFAULT_WEBDAV_FILENAME}`;
  }
  const lastSlash: number = s.lastIndexOf('/');
  const tail: string = s.substring(lastSlash + 1);
  if (tail.indexOf('.') < 0) {
    return `${s}/${DEFAULT_WEBDAV_FILENAME}`;
  }
  return s;
}

const B64_CHARS: string = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';

/** 纯 TypeScript UTF-8 -> Base64 编码，兼容 ArkTS 与宿主 Node。 */
export function encodeBase64Utf8(text: string): string {
  const bytes: number[] = [];
  for (let i = 0; i < text.length; i++) {
    const code: number = text.charCodeAt(i);
    if (code < 0x80) {
      bytes.push(code);
    } else if (code < 0x800) {
      bytes.push(0xC0 | (code >> 6), 0x80 | (code & 0x3F));
    } else if (code >= 0xD800 && code <= 0xDBFF && i + 1 < text.length) {
      const next: number = text.charCodeAt(++i);
      const cp: number = 0x10000 + (((code & 0x3FF) << 10) | (next & 0x3FF));
      bytes.push(
        0xF0 | (cp >> 18),
        0x80 | ((cp >> 12) & 0x3F),
        0x80 | ((cp >> 6) & 0x3F),
        0x80 | (cp & 0x3F)
      );
    } else {
      bytes.push(0xE0 | (code >> 12), 0x80 | ((code >> 6) & 0x3F), 0x80 | (code & 0x3F));
    }
  }
  let out: string = '';
  for (let i = 0; i < bytes.length; i += 3) {
    const b0: number = bytes[i];
    const hasB1: boolean = i + 1 < bytes.length;
    const hasB2: boolean = i + 2 < bytes.length;
    const b1: number = hasB1 ? bytes[i + 1] : 0;
    const b2: number = hasB2 ? bytes[i + 2] : 0;
    const trip: number = (b0 << 16) | (b1 << 8) | b2;
    out += B64_CHARS.charAt((trip >> 18) & 0x3F);
    out += B64_CHARS.charAt((trip >> 12) & 0x3F);
    out += hasB1 ? B64_CHARS.charAt((trip >> 6) & 0x3F) : '=';
    out += hasB2 ? B64_CHARS.charAt(trip & 0x3F) : '=';
  }
  return out;
}

export function buildBasicAuthHeader(username: string, password: string): string {
  return `Basic ${encodeBase64Utf8(`${username}:${password}`)}`;
}
