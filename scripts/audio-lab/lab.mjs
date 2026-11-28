#!/usr/bin/env node
// 治愈系列音频实验室：在桌面把 core-audio 的程序化声音渲染成 WAV + 频谱图。
// core-audio 的 DSP 是纯 ArkTS 子集的 TypeScript，loader.mjs 用 Node 的类型剥离直接加载 .ets。
//
// 用法（用 DevEco 自带的 Node 24，PATH 里有 ffmpeg）:
//   node scripts/audio-lab/lab.mjs render [id ...]   渲染到 audio-lab/out/，可试听（默认全部，24 秒）
//   node scripts/audio-lab/lab.mjs stats [id ...]    只打印统计，不生成图片
//   node scripts/audio-lab/lab.mjs calib             测量每个声音的响度，输出响度补偿表
//   node scripts/audio-lab/lab.mjs mix <id> <id>...  把多个声音按等响度叠起来渲染，听混音效果
//
// 环境变量：LAB_SECONDS=30 改渲染时长。
import { execFileSync } from 'node:child_process';
import path from 'node:path';
import fs from 'node:fs';
import { ets, OUT } from './loader.mjs';

const SAMPLE_RATE = 48000;
const TARGET_DB = -20;
// 「稀疏型」声音（大部分时间安静、偶尔一声）不按平均响度拉满，否则单声会太炸
const SPARSE_TARGET_DB = {
  clock: -29, keyboard: -27, pages: -28, thunder: -30, birds: -27, chimes: -27,
  frogs: -25, crickets: -25, train: -24, cafe: -22,
};

const factory = await ets('sounds/VoiceFactory');
const catalog = await ets('SoundCatalog');

/** 渲染 seconds 秒立体声。warmup 秒的输出丢弃，让随机游走类控制信号先漂一会儿。 */
function renderVoice(voice, seconds, warmup = 0) {
  const frames = Math.round(seconds * SAMPLE_RATE);
  const chunk = 1024;
  const l = new Float32Array(frames);
  const r = new Float32Array(frames);
  const bl = new Float32Array(chunk);
  const br = new Float32Array(chunk);
  for (let i = 0; i < warmup * SAMPLE_RATE; i += chunk) {
    bl.fill(0); br.fill(0);
    voice.render(bl, br, chunk);
  }
  let pos = 0;
  while (pos < frames) {
    bl.fill(0); br.fill(0);
    voice.render(bl, br, chunk);
    const take = Math.min(chunk, frames - pos);
    l.set(bl.subarray(0, take), pos);
    r.set(br.subarray(0, take), pos);
    pos += chunk;
  }
  return { l, r, frames };
}

function writeWav(file, l, r, frames) {
  const buf = Buffer.alloc(44 + frames * 4);
  buf.write('RIFF', 0); buf.writeUInt32LE(36 + frames * 4, 4); buf.write('WAVE', 8);
  buf.write('fmt ', 12); buf.writeUInt32LE(16, 16); buf.writeUInt16LE(1, 20); buf.writeUInt16LE(2, 22);
  buf.writeUInt32LE(SAMPLE_RATE, 24); buf.writeUInt32LE(SAMPLE_RATE * 4, 28); buf.writeUInt16LE(4, 32);
  buf.writeUInt16LE(16, 34); buf.write('data', 36); buf.writeUInt32LE(frames * 4, 40);
  let o = 44;
  for (let i = 0; i < frames; i++) {
    buf.writeInt16LE(Math.max(-32768, Math.min(32767, Math.round(l[i] * 32767))), o); o += 2;
    buf.writeInt16LE(Math.max(-32768, Math.min(32767, Math.round(r[i] * 32767))), o); o += 2;
  }
  fs.writeFileSync(file, buf);
}

const OCTAVE_FREQS = [31, 44, 62, 88, 125, 177, 250, 354, 500, 707, 1000, 1414, 2000, 2828, 4000, 5657, 8000, 11314, 16000];
const BAND_NAMES = ['31', '44', '62', '88', '125', '177', '250', '354', '500', '707', '1k', '1.4k', '2k', '2.8k', '4k', '5.7k', '8k', '11k', '16k'];

/** 统计：峰值、RMS、直流、左右相关、削波数、倍频程带振幅占比（Goertzel）。 */
function analyze(l, r, skipFrames) {
  let peak = 0, sum = 0, dcL = 0, dcR = 0, lr = 0, ll = 0, rr = 0, clipped = 0, bad = 0;
  const n = l.length - skipFrames;
  for (let i = skipFrames; i < l.length; i++) {
    if (!Number.isFinite(l[i]) || !Number.isFinite(r[i])) { bad++; continue; }
    const a = Math.abs(l[i]), b = Math.abs(r[i]);
    if (a > peak) peak = a;
    if (b > peak) peak = b;
    if (a >= 0.999 || b >= 0.999) clipped++;
    const m = (l[i] + r[i]) * 0.5;
    sum += m * m; dcL += l[i]; dcR += r[i]; lr += l[i] * r[i]; ll += l[i] * l[i]; rr += r[i] * r[i];
  }
  const rms = Math.sqrt(sum / n);
  const corr = lr / Math.sqrt(ll * rr + 1e-12);
  const bands = new Array(OCTAVE_FREQS.length).fill(0);
  const windows = Math.min(6, Math.max(1, Math.floor(n / 32768)));
  for (const ch of [l, r]) {
    for (let w = 0; w < windows; w++) {
      const start = skipFrames + Math.floor((n - 32768) * (w + 0.5) / windows);
      for (let b = 0; b < OCTAVE_FREQS.length; b++) {
        const c = 2 * Math.cos(2 * Math.PI * OCTAVE_FREQS[b] / SAMPLE_RATE);
        let s0 = 0, s1 = 0, s2 = 0;
        for (let i = start; i < start + 32768; i++) {
          s0 = ch[i] + c * s1 - s2; s2 = s1; s1 = s0;
        }
        bands[b] += (s1 * s1 + s2 * s2 - c * s1 * s2) / 2;
      }
    }
  }
  const total = bands.reduce((x, y) => x + y, 0) + 1e-12;
  return { peak, rms, dcL: dcL / n, dcR: dcR / n, corr, clipped, bad, bands: bands.map((v) => v / total) };
}

const db = (v) => (v > 0 ? (20 * Math.log10(v)).toFixed(1) : '-inf');

function printStats(id, s, ms, seconds) {
  const spectrum = s.bands.map((b, i) => `${BAND_NAMES[i]}:${(Math.sqrt(b) * 100).toFixed(0).padStart(3)}`).join(' ');
  console.log(`${id.padEnd(18)} peak ${db(s.peak).padStart(6)} dB  rms ${db(s.rms).padStart(6)} dB  corr ${s.corr.toFixed(2)}  dc ${(Math.abs(s.dcL) + Math.abs(s.dcR)).toExponential(1)}  clip ${s.clipped}  NaN ${s.bad}`);
  console.log(`${''.padEnd(18)} 振幅谱(%) ${spectrum}`);
  if (ms !== undefined) {
    console.log(`${''.padEnd(18)} 渲染 ${seconds}s 用时 ${ms}ms（实时占比 ${(ms / (seconds * 10)).toFixed(1)}%）`);
  }
}

function picture(wav, stem) {
  try {
    execFileSync('ffmpeg', ['-hide_banner', '-loglevel', 'error', '-y', '-i', wav,
      '-lavfi', 'showspectrumpic=s=1400x420:legend=0:scale=log:fscale=log:color=intensity:stop=8000', `${stem}.spec.png`]);
    execFileSync('ffmpeg', ['-hide_banner', '-loglevel', 'error', '-y', '-i', wav,
      '-lavfi', 'showwavespic=s=1400x260:colors=#8B7FD6|#F0A86B:scale=sqrt', `${stem}.wave.png`]);
  } catch (e) {
    console.log('  (ffmpeg 图片生成失败，跳过)', String(e.message).split('\n')[0]);
  }
}

const mode = process.argv[2] || 'render';
const args = process.argv.slice(3);
const allIds = [
  ...catalog.SoundCatalog.ambient.map((a) => a.id),
  ...catalog.SoundCatalog.lofi.map((a) => a.id),
];

if (mode === 'mixer') {
  // 混音图自检：模拟 Worker 的用法——起播、中途改轨、播提示音、淡出，确认整条混音路径没有 NaN / 削波
  const { MixerGraph, TrackKind, AudioFormat } = await ets('mixer/MixerGraph');
  const graph = new MixerGraph();
  const frames = AudioFormat.CHUNK_FRAMES;
  const total = Number(process.env.LAB_SECONDS || 16) * SAMPLE_RATE;
  const l = new Float32Array(total), r = new Float32Array(total);
  let peak = 0, bad = 0, maxTracks = 0;
  const samples = [];
  for (let pos = 0, block = 0; pos < total; pos += frames, block++) {
    const sec = pos / SAMPLE_RATE;
    if (block === 2) {
      graph.setTrack(TrackKind.AMBIENT, 'rain_window', 0.7, 300);
      graph.setTrack(TrackKind.LOFI, 'lofi_rain_alley', 0.6, 300);
    }
    if (block === Math.round(5 * SAMPLE_RATE / frames)) {
      graph.setTrack(TrackKind.AMBIENT, 'fireplace', 0.5, 300);
      graph.setTrack(TrackKind.LOFI, 'lofi_bookstore', 0.6, 600);
    }
    if (block === Math.round(9 * SAMPLE_RATE / frames)) {
      graph.playSfx('chime_focus_done');
      graph.removeTrack(TrackKind.AMBIENT, 'rain_window', 400);
    }
    if (block === Math.round(13 * SAMPLE_RATE / frames)) {
      graph.setMaster(0, 2000);
    }
    const pcm = graph.renderChunk();
    maxTracks = Math.max(maxTracks, graph.trackCount());
    for (let i = 0; i < frames; i++) {
      const a = pcm[i * 2] / 32767, b = pcm[i * 2 + 1] / 32767;
      if (!Number.isFinite(a) || !Number.isFinite(b)) bad++;
      peak = Math.max(peak, Math.abs(a), Math.abs(b));
      l[pos + i] = a; r[pos + i] = b;
      if (block % 48 === 0 && i === 0) samples.push({ sec: (pos / SAMPLE_RATE).toFixed(1), peak: Math.abs(a) });
    }
  }
  console.log(`mixer: 峰值 ${db(peak)} dB  非有限值 ${bad}  最多同时在场 ${maxTracks} 轨  结束后 idle=${graph.isIdle()} 轨数=${graph.trackCount()}`);
  // 按 0.5 秒统计 RMS，肉眼确认淡入 / 切换 / 淡出
  const win = SAMPLE_RATE / 2;
  const line = [];
  for (let s0 = 0; s0 + win <= total; s0 += win) {
    let e = 0;
    for (let i = s0; i < s0 + win; i++) e += l[i] * l[i];
    line.push(`${(s0 / SAMPLE_RATE).toFixed(1)}s:${db(Math.sqrt(e / win))}`);
  }
  console.log(line.join('  '));
} else if (mode === 'mix') {
  fs.mkdirSync(OUT, { recursive: true });
  const seconds = Number(process.env.LAB_SECONDS || 30);
  const voices = args.map((id) => factory.VoiceFactory.create(id, SAMPLE_RATE)).filter(Boolean);
  const { l, r, frames } = renderVoice({
    render: (a, b, n) => { for (const v of voices) v.render(a, b, n); },
  }, seconds, 4);
  const wav = path.join(OUT, `mix_${args.join('+')}.wav`);
  writeWav(wav, l, r, frames);
  picture(wav, wav.replace(/\.wav$/, ''));
  printStats(`mix(${args.length})`, analyze(l, r, 2 * SAMPLE_RATE));
  console.log(wav);
} else if (mode === 'render' || mode === 'stats') {
  fs.mkdirSync(OUT, { recursive: true });
  const seconds = Number(process.env.LAB_SECONDS || 24);
  const ids = args.length ? args : allIds;
  for (const id of ids) {
    const voice = factory.VoiceFactory.create(id, SAMPLE_RATE);
    if (!voice) { console.log(`${id}: 未知声音`); continue; }
    const t0 = Date.now();
    const { l, r, frames } = renderVoice(voice, seconds, 4);
    const s = analyze(l, r, 2 * SAMPLE_RATE);
    printStats(id, s, Date.now() - t0, seconds);
    if (mode === 'render') {
      const wav = path.join(OUT, `${id}.wav`);
      writeWav(wav, l, r, frames);
      picture(wav, path.join(OUT, id));
    }
  }
} else if (mode === 'calib') {
  // 目标：推子 70% 时各声音响度接近；同时限制峰值不超过 -4.5 dBFS
  const seconds = Number(process.env.LAB_SECONDS || 30);
  const rows = [];
  for (const id of (args.length ? args : allIds)) {
    const voice = factory.VoiceFactory.create(id, SAMPLE_RATE, true);
    if (!voice) continue;
    const { l, r } = renderVoice(voice, seconds, 4);
    const s = analyze(l, r, 2 * SAMPLE_RATE);
    const target = Math.pow(10, (SPARSE_TARGET_DB[id] ?? TARGET_DB) / 20);
    let trim = target / (s.rms + 1e-9);
    trim = Math.min(trim, 0.59 / (s.peak + 1e-9));
    trim = Math.max(0.005, Math.min(80, trim));
    rows.push({ id, trim, rmsDb: db(s.rms), peakDb: db(s.peak), afterDb: db(s.rms * trim) });
    console.log(`${id.padEnd(18)} rms ${db(s.rms).padStart(6)} dB  peak ${db(s.peak).padStart(6)} dB  → trim ${trim.toFixed(3)}  校准后 rms ${rows[rows.length - 1].afterDb} dB`);
  }
  console.log('\n// 粘贴到 SoundCatalog.trims');
  for (const row of rows) {
    console.log(`    { id: '${row.id}', trim: ${row.trim.toFixed(3)} },`);
  }
} else {
  console.log('用法: lab.mjs [render|stats|calib|mix] [id ...]');
}
