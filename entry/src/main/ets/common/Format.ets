/** 时间与文案的格式化。 */

/** 秒 → mm:ss；超过一小时 → h:mm:ss。 */
export function formatClock(totalSeconds: number): string {
  const s: number = Math.max(0, Math.floor(totalSeconds));
  const hours: number = Math.floor(s / 3600);
  const minutes: number = Math.floor((s % 3600) / 60);
  const seconds: number = s % 60;
  if (hours > 0) {
    return `${hours}:${pad2(minutes)}:${pad2(seconds)}`;
  }
  return `${pad2(minutes)}:${pad2(seconds)}`;
}

function pad2(n: number): string {
  return n < 10 ? `0${n}` : `${n}`;
}

/** 秒 →「N 分」或「N 小时 M 分」。 */
export function formatDuration(totalSeconds: number): string {
  const minutes: number = Math.floor(Math.max(0, totalSeconds) / 60);
  if (minutes < 60) {
    return `${minutes} 分`;
  }
  const hours: number = Math.floor(minutes / 60);
  const rest: number = minutes % 60;
  return rest > 0 ? `${hours} 小时 ${rest} 分` : `${hours} 小时`;
}

/** 混音台上的音量：0~1 → 0~100 的整数。 */
export function volumePercent(gain: number): number {
  return Math.round(Math.max(0, Math.min(1, gain)) * 100);
}

export function percentToVolume(percent: number): number {
  return Math.max(0, Math.min(100, percent)) / 100;
}
