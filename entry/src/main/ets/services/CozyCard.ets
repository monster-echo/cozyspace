import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { FormBridge, FormIdStore, FormSnapshotStore } from 'core-widget';
import { PrefsStore } from 'core-storage';

const TAG: string = 'CozyCard';

/** 桌面 2×2 / 2×4 卡片要显示的数据：全部是基础类型，卡片侧逐个接收。 */
export interface CardSnapshot {
  hasToday: boolean;
  todayMinutes: number;
  streakDays: number;
  sceneName: string;
  /** 场景主色（#rrggbb），卡片渐变起点；空串 = 没有场景 */
  sceneTint: string;
  phaseName: string;
  focusing: boolean;
  hint: string;
  activeTodoTitle: string;
  todo1: string;
  todo2: string;
  undoneCount: number;
}

/** 注入卡片页面的绑定数据。 */
export interface CardPayload {
  hasToday: boolean;
  todayMinutes: number;
  streakDays: number;
  sceneName: string;
  sceneTint: string;
  phaseName: string;
  focusing: boolean;
  hint: string;
  activeTodoTitle: string;
  todo1: string;
  todo2: string;
  undoneCount: number;
}

/**
 * 桌面 2×2 与 2×4 卡片的数据同步。
 * 主进程把「今日专注 + 上次场景 + 待办摘录」写成 Preferences 快照，再推给桌面上已有的卡片；
 * 卡片进程只读快照，不启动音频、不碰数据库。
 */
export class CozyCard {
  static readonly PREFS_NAME: string = 'cozy_space_prefs';

  static emptySnapshot(): CardSnapshot {
    const snapshot: CardSnapshot = {
      hasToday: false,
      todayMinutes: 0,
      streakDays: 0,
      sceneName: '雨夜书房',
      sceneTint: '#2B3350',
      phaseName: '夜晚',
      focusing: false,
      hint: '点按开始',
      activeTodoTitle: '',
      todo1: '',
      todo2: '',
      undoneCount: 0
    };
    return snapshot;
  }

  static toPayload(snapshot: CardSnapshot): CardPayload {
    const payload: CardPayload = {
      hasToday: snapshot.hasToday,
      todayMinutes: snapshot.todayMinutes,
      streakDays: snapshot.streakDays,
      sceneName: snapshot.sceneName,
      sceneTint: snapshot.sceneTint,
      phaseName: snapshot.phaseName,
      focusing: snapshot.focusing,
      hint: snapshot.hint,
      activeTodoTitle: snapshot.activeTodoTitle,
      todo1: snapshot.todo1,
      todo2: snapshot.todo2,
      undoneCount: snapshot.undoneCount
    };
    return payload;
  }

  /** 卡片进程：读快照；旧版本或空数据时给一个可用的默认值，卡片不空白。 */
  static read(prefs: PrefsStore): CardSnapshot {
    const json: string = FormSnapshotStore.readSnapshot(prefs);
    if (json.length === 0) {
      return CozyCard.emptySnapshot();
    }
    try {
      const raw: CardSnapshot = JSON.parse(json) as CardSnapshot;
      if (!raw) {
        return CozyCard.emptySnapshot();
      }
      const snapshot: CardSnapshot = {
        hasToday: raw.hasToday === true,
        todayMinutes: typeof raw.todayMinutes === 'number' ? Math.max(0, raw.todayMinutes) : 0,
        streakDays: typeof raw.streakDays === 'number' ? Math.max(0, raw.streakDays) : 0,
        sceneName: typeof raw.sceneName === 'string' ? raw.sceneName : '',
        sceneTint: typeof raw.sceneTint === 'string' && raw.sceneTint.startsWith('#') ? raw.sceneTint : '#2B3350',
        phaseName: typeof raw.phaseName === 'string' ? raw.phaseName : '',
        focusing: raw.focusing === true,
        hint: typeof raw.hint === 'string' && raw.hint.length > 0 ? raw.hint : '点按开始',
        activeTodoTitle: typeof raw.activeTodoTitle === 'string' ? raw.activeTodoTitle : '',
        todo1: typeof raw.todo1 === 'string' ? raw.todo1 : '',
        todo2: typeof raw.todo2 === 'string' ? raw.todo2 : '',
        undoneCount: typeof raw.undoneCount === 'number' ? Math.max(0, raw.undoneCount) : 0
      };
      return snapshot;
    } catch (e) {
      hilog.warn(0x0001, TAG, 'snapshot parse failed %{public}s', JSON.stringify(e));
      return CozyCard.emptySnapshot();
    }
  }

  /** 主进程：写快照 + 刷新已经放在桌面上的卡片。失败不影响专注主流程。 */
  static publish(context: common.Context, prefs: PrefsStore, snapshot: CardSnapshot): void {
    try {
      FormSnapshotStore.saveSnapshot(prefs, JSON.stringify(snapshot));
      prefs.flush().catch((): void => {
      });
      FormBridge.updateAll(context, CozyCard.toPayload(snapshot));
    } catch (e) {
      hilog.warn(0x0001, TAG, 'publish failed %{public}s', JSON.stringify(e));
    }
  }

  static trackForm(context: common.Context, formId: string): void {
    FormIdStore.add(context, formId);
  }

  static forgetForm(context: common.Context, formId: string): void {
    FormIdStore.remove(context, formId);
  }
}
