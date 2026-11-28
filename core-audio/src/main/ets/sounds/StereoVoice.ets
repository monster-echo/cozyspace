/**
 * 混音器里的一个「声部」：往左右浮点缓冲区累加样本。
 * 环境音、Lofi 电台、一次性提示音都实现它；缓冲区由混音器提供并清零，声部只管往里加。
 */
export class StereoVoice {
  /** 渲染 n 帧，累加进 l / r。 */
  render(l: Float32Array, r: Float32Array, n: number): void {
  }

  /** 回到初始状态。 */
  reset(): void {
  }

  /** 是否已经静音（一次性音效播完、停掉的电台）。混音器据此回收声部。 */
  isSilent(): boolean {
    return false;
  }
}
