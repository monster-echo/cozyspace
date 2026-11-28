// 音频实验室的 .ets 加载器：把 core-audio 里纯 ArkTS 子集的源码当 TypeScript 直接跑在 Node 上。
// 解析：无扩展名的相对导入 → .ets；加载：用 Node 自带的类型剥离去掉类型标注。
import { registerHooks, stripTypeScriptTypes } from 'node:module';
import { pathToFileURL, fileURLToPath } from 'node:url';
import nodefs from 'node:fs';
import path from 'node:path';

export const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
export const ETS = path.join(ROOT, 'core-audio/src/main/ets');
export const OUT = path.join(ROOT, 'audio-lab/out');

registerHooks({
  resolve(specifier, context, nextResolve) {
    if (specifier.startsWith('.') && context.parentURL && context.parentURL.includes('/core-audio/')) {
      const base = path.resolve(path.dirname(fileURLToPath(context.parentURL)), specifier);
      for (const ext of ['.ets', '.ts']) {
        const cand = base + ext;
        if (nodefs.existsSync(cand)) {
          return { url: pathToFileURL(cand).href, format: 'module', shortCircuit: true };
        }
      }
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (url.endsWith('.ets')) {
      const src = nodefs.readFileSync(fileURLToPath(url), 'utf8');
      return { format: 'module', source: stripTypeScriptTypes(src, { mode: 'strip' }), shortCircuit: true };
    }
    return nextLoad(url, context);
  },
});

/** 导入 core-audio/src/main/ets 下的模块，rel 形如 'dsp/Grains'。 */
export function ets(rel) {
  return import(pathToFileURL(path.join(ETS, `${rel}.ets`)).href);
}
