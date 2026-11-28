import { avSession } from '@kit.AVSessionKit';
import { common, WantAgent, wantAgent } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const TAG: string = 'CoreMediaSession';

/** 系统播控回调：锁屏、控制中心、耳机线控、蓝牙按键都会落到这里。 */
export interface MediaCommands {
  onPlay: () => void;
  onPause: () => void;
  onStop: () => void;
  /** 下一台 / 上一台 Lofi 电台；没有电台在播时可为空实现 */
  onNext: () => void;
  onPrevious: () => void;
}

/**
 * AVSession 封装：把「正在播什么、能不能播控」交给系统的媒体中心。
 *
 * 踩过的坑（来自棱镜播放器）：命令回调只能在 createAVSession 之后挂一次，
 * 之后换曲目只替换 callbacks；重复 on 会让一次「下一首」连跳好几首。
 */
export class MediaSession {
  private session: avSession.AVSession | null = null;
  private commands: MediaCommands | null = null;
  private launchReady: boolean = false;

  get isActive(): boolean {
    return this.session !== null;
  }

  async start(context: common.UIAbilityContext, assetId: string, title: string, subtitle: string,
    artist: string, commands: MediaCommands): Promise<void> {
    try {
      if (!this.session) {
        this.session = await avSession.createAVSession(context, 'CozyAudioSession', 'audio');
        this.session.on('play', (): void => {
          if (this.commands) {
            this.commands.onPlay();
          }
        });
        this.session.on('pause', (): void => {
          if (this.commands) {
            this.commands.onPause();
          }
        });
        // on() 是按命令名重载的，三条命令各写各的 try：任何一条在当前设备上不可用都不影响其余
        try {
          this.session.on('stop', (): void => {
            if (this.commands) {
              this.commands.onStop();
            }
          });
        } catch (_e) {
          hilog.info(0x0001, TAG, 'command stop not supported on this device');
        }
        try {
          this.session.on('playNext', (): void => {
            if (this.commands) {
              this.commands.onNext();
            }
          });
        } catch (_e) {
          hilog.info(0x0001, TAG, 'command playNext not supported on this device');
        }
        try {
          this.session.on('playPrevious', (): void => {
            if (this.commands) {
              this.commands.onPrevious();
            }
          });
        } catch (_e) {
          hilog.info(0x0001, TAG, 'command playPrevious not supported on this device');
        }
        await this.session.activate();
      }
      this.commands = commands;
      const metadata: avSession.AVMetadata = {
        assetId: assetId,
        title: title,
        subtitle: subtitle,
        artist: artist,
        album: '治愈空间',
        // 环境音是无限循环，没有固定时长
        duration: -1
      };
      await this.session.setAVMetadata(metadata);
      await this.attachLaunchAbility(context);
      hilog.debug(0x0001, TAG, 'session ready title=%{public}s', title);
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      hilog.warn(0x0001, TAG, 'session setup failed code=%{public}d msg=%{public}s',
        err && err.code ? err.code : 0, err && err.message ? err.message : String(e));
    }
  }

  async setPlaying(isPlaying: boolean): Promise<void> {
    if (!this.session) {
      return;
    }
    try {
      const state: avSession.AVPlaybackState = {
        state: isPlaying ? avSession.PlaybackState.PLAYBACK_STATE_PLAY
          : avSession.PlaybackState.PLAYBACK_STATE_PAUSE,
        position: {
          elapsedTime: 0,
          updateTime: Date.now()
        },
        speed: 1.0,
        loopMode: avSession.LoopMode.LOOP_MODE_SINGLE
      };
      await this.session.setAVPlaybackState(state);
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      hilog.warn(0x0001, TAG, 'state update failed code=%{public}d msg=%{public}s',
        err && err.code ? err.code : 0, err && err.message ? err.message : String(e));
    }
  }

  /** 暂停后让出媒体中心（不再占着「正在播放」卡片），但保留会话以便快速恢复。 */
  async deactivate(): Promise<void> {
    if (!this.session) {
      return;
    }
    try {
      await this.session.deactivate();
    } catch (_e) {
      // Ignore
    }
  }

  async activate(): Promise<void> {
    if (!this.session) {
      return;
    }
    try {
      await this.session.activate();
    } catch (_e) {
      // Ignore
    }
  }

  async release(): Promise<void> {
    if (!this.session) {
      return;
    }
    try {
      await this.session.deactivate();
      await this.session.destroy();
    } catch (_e) {
      // Ignore
    } finally {
      this.session = null;
      this.commands = null;
      this.launchReady = false;
    }
  }

  /** 点通知 / 锁屏卡片回到应用。 */
  private async attachLaunchAbility(context: common.UIAbilityContext): Promise<void> {
    if (this.launchReady || !this.session) {
      return;
    }
    try {
      const info: wantAgent.WantAgentInfo = {
        wants: [{
          bundleName: context.abilityInfo.bundleName,
          abilityName: context.abilityInfo.name
        }],
        operationType: wantAgent.OperationType.START_ABILITY,
        requestCode: 100,
        wantAgentFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
      };
      const agent: WantAgent = await wantAgent.getWantAgent(info);
      await this.session.setLaunchAbility(agent);
      this.launchReady = true;
    } catch (_e) {
      // 媒体中心仍能控制播放，只是点击不跳转
    }
  }
}
