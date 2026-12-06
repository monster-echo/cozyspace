/**
 * 纯 TypeScript 待办领域逻辑（零原生依赖，宿主机与 ArkTS 双端通用）：
 * - 向后兼容解析旧版 Preferences JSON
 * - 优先级 / 标签 / 目标番茄数规范化
 * - 筛选、排序、专注时长与完成番茄数自动记账、多端按 ID 合并
 */

export type TodoPriority = 'high' | 'medium' | 'low';

export type TodoFilter = 'undone' | 'high' | 'done';

export interface TodoItem {
  id: string;
  title: string;
  done: boolean;
  createdAt: number;
  priority: TodoPriority;
  tag: string;
  targetPomodoros: number;
  completedPomodoros: number;
  focusedSeconds: number;
  note?: string;
  updatedAt?: number;
}

export const TODO_TAGS: string[] = ['工作', '学习', '阅读', '创作', '生活'];

export const MAX_ACTIVE_TODOS: number = 100;

export function normalizePriority(raw: string | undefined): TodoPriority {
  if (raw === 'high' || raw === 'medium' || raw === 'low') {
    return raw;
  }
  return 'medium';
}

export function priorityRank(p: TodoPriority): number {
  if (p === 'high') {
    return 0;
  }
  if (p === 'medium') {
    return 1;
  }
  return 2;
}

export function priorityLabel(p: TodoPriority): string {
  if (p === 'high') {
    return '高优';
  }
  if (p === 'low') {
    return '低优';
  }
  return '普通';
}

export function clampTargetPomodoros(raw: number | undefined): number {
  if (typeof raw !== 'number' || isNaN(raw)) {
    return 1;
  }
  const rounded: number = Math.round(raw);
  return Math.max(1, Math.min(8, rounded));
}

export function normalizeTodoItem(raw: Partial<TodoItem> | null | undefined): TodoItem | null {
  if (!raw || typeof raw.id !== 'string' || typeof raw.title !== 'string') {
    return null;
  }
  const id: string = raw.id.trim();
  const title: string = raw.title.trim();
  if (id.length === 0 || title.length === 0) {
    return null;
  }
  const createdAt: number = typeof raw.createdAt === 'number' && raw.createdAt > 0 ? raw.createdAt : Date.now();
  const updatedAt: number = typeof raw.updatedAt === 'number' && raw.updatedAt > 0 ? raw.updatedAt : createdAt;
  const completedPomodoros: number = typeof raw.completedPomodoros === 'number' && raw.completedPomodoros > 0
    ? Math.floor(raw.completedPomodoros) : 0;
  const focusedSeconds: number = typeof raw.focusedSeconds === 'number' && raw.focusedSeconds > 0
    ? Math.floor(raw.focusedSeconds) : 0;
  const tag: string = typeof raw.tag === 'string' ? raw.tag.trim() : '';
  const note: string = typeof raw.note === 'string' ? raw.note.trim() : '';
  return {
    id: id,
    title: title,
    done: raw.done === true,
    createdAt: createdAt,
    priority: normalizePriority(raw.priority),
    tag: tag,
    targetPomodoros: clampTargetPomodoros(raw.targetPomodoros),
    completedPomodoros: completedPomodoros,
    focusedSeconds: focusedSeconds,
    note: note,
    updatedAt: updatedAt
  };
}

export function normalizeTodoArray(rawList: Partial<TodoItem>[]): TodoItem[] {
  const out: TodoItem[] = [];
  const seen: Set<string> = new Set<string>();
  for (let i = 0; i < rawList.length; i++) {
    const item: TodoItem | null = normalizeTodoItem(rawList[i]);
    if (item && !seen.has(item.id)) {
      seen.add(item.id);
      out.push(item);
    }
  }
  return out;
}

export function parseTodoList(jsonText: string): TodoItem[] {
  if (!jsonText || jsonText.trim().length === 0) {
    return [];
  }
  try {
    const parsed = JSON.parse(jsonText) as Partial<TodoItem>[];
    if (!Array.isArray(parsed)) {
      return [];
    }
    return normalizeTodoArray(parsed);
  } catch (_e) {
    return [];
  }
}

export function sortTodos(items: TodoItem[], activeTodoId: string = ''): TodoItem[] {
  const copy: TodoItem[] = items.slice();
  copy.sort((a: TodoItem, b: TodoItem): number => {
    if (a.done !== b.done) {
      return a.done ? 1 : -1;
    }
    if (!a.done) {
      const aActive: boolean = activeTodoId.length > 0 && a.id === activeTodoId;
      const bActive: boolean = activeTodoId.length > 0 && b.id === activeTodoId;
      if (aActive !== bActive) {
        return aActive ? -1 : 1;
      }
      const pr: number = priorityRank(a.priority) - priorityRank(b.priority);
      if (pr !== 0) {
        return pr;
      }
      return a.createdAt - b.createdAt;
    }
    const ua: number = a.updatedAt ?? a.createdAt;
    const ub: number = b.updatedAt ?? b.createdAt;
    return ub - ua;
  });
  return copy;
}

export function filterTodos(items: TodoItem[], filter: TodoFilter, activeTodoId: string = ''): TodoItem[] {
  const sorted: TodoItem[] = sortTodos(items, activeTodoId);
  const out: TodoItem[] = [];
  for (let i = 0; i < sorted.length; i++) {
    const item: TodoItem = sorted[i];
    if (filter === 'done') {
      if (item.done) {
        out.push(item);
      }
    } else if (filter === 'high') {
      if (!item.done && item.priority === 'high') {
        out.push(item);
      }
    } else {
      if (!item.done) {
        out.push(item);
      }
    }
  }
  return out;
}

export function countUndoneTodos(items: TodoItem[]): number {
  let count: number = 0;
  for (let i = 0; i < items.length; i++) {
    if (!items[i].done) {
      count += 1;
    }
  }
  return count;
}

export function countHighTodos(items: TodoItem[]): number {
  let count: number = 0;
  for (let i = 0; i < items.length; i++) {
    if (!items[i].done && items[i].priority === 'high') {
      count += 1;
    }
  }
  return count;
}

export function countDoneTodos(items: TodoItem[]): number {
  let count: number = 0;
  for (let i = 0; i < items.length; i++) {
    if (items[i].done) {
      count += 1;
    }
  }
  return count;
}

export function creditTodoFocus(items: TodoItem[], todoId: string, seconds: number,
  completedPomodoro: boolean, nowMs: number): TodoItem[] {
  if (!todoId || seconds <= 0) {
    return items;
  }
  const addSec: number = Math.max(0, Math.floor(seconds));
  const out: TodoItem[] = [];
  for (let i = 0; i < items.length; i++) {
    const t: TodoItem = items[i];
    if (t.id === todoId) {
      out.push({
        id: t.id,
        title: t.title,
        done: t.done,
        createdAt: t.createdAt,
        priority: t.priority,
        tag: t.tag,
        targetPomodoros: t.targetPomodoros,
        completedPomodoros: t.completedPomodoros + (completedPomodoro ? 1 : 0),
        focusedSeconds: t.focusedSeconds + addSec,
        note: t.note ?? '',
        updatedAt: nowMs
      });
    } else {
      out.push(t);
    }
  }
  return out;
}

/** 多端或备份合并：同 ID 待办取最新编辑内容，专注时长与已完成番茄数取最大值避免回退。 */
export function mergeTodoLists(local: TodoItem[], remote: TodoItem[]): TodoItem[] {
  const byId: Map<string, TodoItem> = new Map<string, TodoItem>();
  for (let i = 0; i < local.length; i++) {
    const item: TodoItem | null = normalizeTodoItem(local[i]);
    if (item) {
      byId.set(item.id, item);
    }
  }
  for (let i = 0; i < remote.length; i++) {
    const inc: TodoItem | null = normalizeTodoItem(remote[i]);
    if (!inc) {
      continue;
    }
    const prev: TodoItem | undefined = byId.get(inc.id);
    if (!prev) {
      byId.set(inc.id, inc);
      continue;
    }
    const prevTs: number = prev.updatedAt ?? prev.createdAt;
    const incTs: number = inc.updatedAt ?? inc.createdAt;
    const newer: TodoItem = incTs >= prevTs ? inc : prev;
    byId.set(inc.id, {
      id: inc.id,
      title: newer.title,
      done: newer.done,
      createdAt: Math.min(prev.createdAt, inc.createdAt),
      priority: newer.priority,
      tag: newer.tag,
      targetPomodoros: newer.targetPomodoros,
      completedPomodoros: Math.max(prev.completedPomodoros, inc.completedPomodoros),
      focusedSeconds: Math.max(prev.focusedSeconds, inc.focusedSeconds),
      note: newer.note ?? '',
      updatedAt: Math.max(prevTs, incTs)
    });
  }
  const merged: TodoItem[] = [];
  byId.forEach((v: TodoItem): void => {
    merged.push(v);
  });
  return sortTodos(merged);
}
