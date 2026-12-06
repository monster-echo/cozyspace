import { relationalStore } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { FocusSession } from './Types';

const TAG: string = 'CozyDb';

/** 按天汇总的专注时长。 */
export interface DayMinutes {
  /** 本地日期 YYYY-MM-DD */
  dayKey: string;
  seconds: number;
}

/** 按标签汇总的专注时长。 */
export class TagMinutes {
  tag: string;
  seconds: number;

  constructor(tag: string, seconds: number) {
    this.tag = tag;
    this.seconds = seconds;
  }
}

/**
 * 专注记录库（SQLite）。只存一种数据：专注记录。
 * 其余轻量状态（偏好、待办、混音、摆件）都在 Preferences 里。
 */
export class CozyDatabase {
  private static readonly DB_NAME: string = 'cozy_space.db';
  private store: relationalStore.RdbStore | null = null;

  async open(context: common.Context): Promise<void> {
    if (this.store) {
      return;
    }
    try {
      const config: relationalStore.StoreConfig = {
        name: CozyDatabase.DB_NAME,
        securityLevel: relationalStore.SecurityLevel.S1
      };
      const store: relationalStore.RdbStore = await relationalStore.getRdbStore(context, config);
      await store.executeSql(`CREATE TABLE IF NOT EXISTS focus_session (
        id TEXT PRIMARY KEY,
        tag TEXT NOT NULL,
        mode TEXT NOT NULL,
        planned_minutes INTEGER NOT NULL,
        actual_seconds INTEGER NOT NULL,
        scene_id TEXT NOT NULL,
        completed INTEGER NOT NULL,
        started_at INTEGER NOT NULL,
        ended_at INTEGER NOT NULL,
        note TEXT DEFAULT '',
        todo_id TEXT DEFAULT '',
        undistracted INTEGER DEFAULT 0)`);
      // v1.1 平滑升级：为旧库安全补齐 note、todo_id 与 undistracted 列（已存在时忽略异常）
      try {
        await store.executeSql(`ALTER TABLE focus_session ADD COLUMN note TEXT DEFAULT ''`);
      } catch (_e) {
        // column already exists
      }
      try {
        await store.executeSql(`ALTER TABLE focus_session ADD COLUMN todo_id TEXT DEFAULT ''`);
      } catch (_e) {
        // column already exists
      }
      try {
        await store.executeSql('ALTER TABLE focus_session ADD COLUMN undistracted INTEGER DEFAULT 0');
      } catch (_e) {
        // column already exists
      }
      await store.executeSql('CREATE INDEX IF NOT EXISTS idx_session_started ON focus_session (started_at)');
      this.store = store;
      hilog.info(0x0001, TAG, 'database ready');
    } catch (e) {
      hilog.error(0x0001, TAG, 'open failed: %{public}s', JSON.stringify(e));
    }
  }

  async insertSession(session: FocusSession): Promise<void> {
    if (!this.store) {
      return;
    }
    const row: relationalStore.ValuesBucket = {
      'id': session.id,
      'tag': session.tag,
      'mode': session.mode,
      'planned_minutes': session.plannedMinutes,
      'actual_seconds': session.actualSeconds,
      'scene_id': session.sceneId,
      'completed': session.completed ? 1 : 0,
      'started_at': session.startedAt,
      'ended_at': session.endedAt,
      'note': session.note ?? '',
      'todo_id': session.todoId ?? '',
      'undistracted': session.undistracted === true ? 1 : 0
    };
    await this.store.insert('focus_session', row, relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
  }

  async updateSessionNote(id: string, note: string): Promise<void> {
    if (!this.store || !id) {
      return;
    }
    const args: relationalStore.ValueType[] = [note, id];
    await this.store.executeSql('UPDATE focus_session SET note = ? WHERE id = ?', args);
  }

  async deleteSession(id: string): Promise<void> {
    if (!this.store) {
      return;
    }
    const args: relationalStore.ValueType[] = [id];
    await this.store.executeSql('DELETE FROM focus_session WHERE id = ?', args);
  }

  /** 某个时间点之后的全部记录，按开始时间升序。 */
  async sessionsSince(sinceMs: number): Promise<FocusSession[]> {
    if (!this.store) {
      return [];
    }
    const args: relationalStore.ValueType[] = [sinceMs];
    const rs: relationalStore.ResultSet = await this.store.querySql(
      'SELECT id, tag, mode, planned_minutes, actual_seconds, scene_id, completed, started_at, ended_at, note, todo_id, undistracted '
      + 'FROM focus_session WHERE started_at >= ? ORDER BY started_at ASC', args);
    const out: FocusSession[] = [];
    try {
      if (rs.goToFirstRow()) {
        do {
          out.push(CozyDatabase.readRow(rs));
        } while (rs.goToNextRow());
      }
    } finally {
      rs.close();
    }
    return out;
  }

  async allSessions(): Promise<FocusSession[]> {
    if (!this.store) {
      return [];
    }
    const rs: relationalStore.ResultSet = await this.store.querySql(
      'SELECT id, tag, mode, planned_minutes, actual_seconds, scene_id, completed, started_at, ended_at, note, todo_id, undistracted '
      + 'FROM focus_session ORDER BY started_at ASC');
    const out: FocusSession[] = [];
    try {
      if (rs.goToFirstRow()) {
        do {
          out.push(CozyDatabase.readRow(rs));
        } while (rs.goToNextRow());
      }
    } finally {
      rs.close();
    }
    return out;
  }

  /** 全部专注的总秒数（含没走完的番茄钟）——星光的来源。 */
  async focusSeconds(): Promise<number> {
    if (!this.store) {
      return 0;
    }
    const rs: relationalStore.ResultSet = await this.store.querySql(
      'SELECT SUM(actual_seconds) AS total FROM focus_session');
    let total: number = 0;
    try {
      if (rs.goToFirstRow()) {
        total = rs.getLong(rs.getColumnIndex('total'));
      }
    } finally {
      rs.close();
    }
    return total;
  }

  async clearAll(): Promise<void> {
    if (!this.store) {
      return;
    }
    await this.store.executeSql('DELETE FROM focus_session');
  }

  async replaceAll(sessions: FocusSession[]): Promise<void> {
    if (!this.store) {
      return;
    }
    for (let i = 0; i < sessions.length; i++) {
      await this.insertSession(sessions[i]);
    }
  }

  private static readRow(rs: relationalStore.ResultSet): FocusSession {
    const noteIdx: number = rs.getColumnIndex('note');
    const todoIdx: number = rs.getColumnIndex('todo_id');
    const undisIdx: number = rs.getColumnIndex('undistracted');
    const noteVal: string = noteIdx >= 0 && !rs.isColumnNull(noteIdx) ? rs.getString(noteIdx) : '';
    const todoVal: string = todoIdx >= 0 && !rs.isColumnNull(todoIdx) ? rs.getString(todoIdx) : '';
    const undisVal: boolean = undisIdx >= 0 && !rs.isColumnNull(undisIdx) ? rs.getLong(undisIdx) === 1 : false;
    return {
      id: rs.getString(rs.getColumnIndex('id')),
      tag: rs.getString(rs.getColumnIndex('tag')),
      mode: rs.getString(rs.getColumnIndex('mode')),
      plannedMinutes: rs.getLong(rs.getColumnIndex('planned_minutes')),
      actualSeconds: rs.getLong(rs.getColumnIndex('actual_seconds')),
      sceneId: rs.getString(rs.getColumnIndex('scene_id')),
      completed: rs.getLong(rs.getColumnIndex('completed')) === 1,
      startedAt: rs.getLong(rs.getColumnIndex('started_at')),
      endedAt: rs.getLong(rs.getColumnIndex('ended_at')),
      note: noteVal,
      todoId: todoVal,
      undistracted: undisVal
    };
  }
}
