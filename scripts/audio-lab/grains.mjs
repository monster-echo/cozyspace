#!/usr/bin/env node
// 颗粒声部单测：逐个触发，确认输出全是有限值并打印峰值。
// 用法: node scripts/audio-lab/grains.mjs
import { ets } from './loader.mjs';

const G = await ets('dsp/Grains');
const { Rng } = await ets('dsp/Rng');
const rng = new Rng(3);
const SR = 48000;

function test(name, grain, trigger) {
  const l = new Float32Array(SR), r = new Float32Array(SR);
  const pool = new G.GrainPool(2, () => grain());
  const g = pool.spawn();
  trigger(g);
  pool.render(l, r, l.length);
  let bad = 0, peak = 0, energy = 0;
  for (const v of l) { if (!Number.isFinite(v)) bad++; else { peak = Math.max(peak, Math.abs(v)); energy += v * v; } }
  console.log(`${name.padEnd(6)} 非有限值 ${String(bad).padStart(4)}  峰值 ${peak.toFixed(4)}  RMS ${Math.sqrt(energy / l.length).toFixed(5)}`);
}

test('Res', () => new G.ResGrain(rng), (g) => g.trigger(3200, 12, 0.4, 0.7, 0.12, 0, SR));
test('ResLo', () => new G.ResGrain(rng), (g) => g.trigger(300, 40, 0.8, 0.5, 0.12, 0, SR));
test('Tone', () => new G.ToneGrain(SR), (g) => g.trigger(1400, 900, 2, 0.5, 3, 12, 0.12, 0, null, 0, 0, 0, 0, 0, 0.6));
test('Swish', () => new G.SwishGrain(rng, SR), (g) => g.trigger(2200, 3000, 2400, 4, 50, 0.03, 0.15, 1.2, 0, SR));
test('Bell', () => new G.BellGrain(), (g) => g.trigger(2000, Float32Array.from([1, 2.76, 5.4]), Float32Array.from([1, 0.5, 0.2]), Float32Array.from([0.5, 0.3, 0.15]), 0.07, 0, SR));
