import { suite, ok, eq } from './harness';
import {
  TodoItem,
  clampTargetPomodoros,
  countDoneTodos,
  countHighTodos,
  countUndoneTodos,
  creditTodoFocus,
  filterTodos,
  mergeTodoLists,
  parseTodoList,
  sortTodos
} from '../entry/src/main/ets/model/TodoLogic';

suite('todo model compatibility, filtering, focus crediting & merge', () => {
  // Backward compatibility with v1.0 TodoItem JSON (missing priority/tag/targetPomodoros/focusedSeconds)
  const legacyJson = JSON.stringify([
    { id: 't1', title: '复习高数第三章', done: false, createdAt: 1000 },
    { id: 't2', title: '整理读书笔记', done: true, createdAt: 2000 }
  ]);
  const parsed = parseTodoList(legacyJson);
  eq(parsed.length, 2, 'parses legacy v1.0 todo array');
  eq(parsed[0].priority, 'medium', 'defaults missing priority to medium');
  eq(parsed[0].targetPomodoros, 1, 'defaults missing targetPomodoros to 1');
  eq(parsed[0].completedPomodoros, 0, 'defaults missing completedPomodoros to 0');
  eq(parsed[0].focusedSeconds, 0, 'defaults missing focusedSeconds to 0');

  eq(clampTargetPomodoros(0), 1, 'clamps min target pomodoros to 1');
  eq(clampTargetPomodoros(12), 8, 'clamps max target pomodoros to 8');

  const sample: TodoItem[] = [
    {
      id: 'low1', title: '浇花', done: false, createdAt: 100,
      priority: 'low', tag: '生活', targetPomodoros: 1, completedPomodoros: 0, focusedSeconds: 0
    },
    {
      id: 'high1', title: '完成架构设计文档', done: false, createdAt: 200,
      priority: 'high', tag: '工作', targetPomodoros: 4, completedPomodoros: 1, focusedSeconds: 1500
    },
    {
      id: 'med1', title: '精读论文', done: false, createdAt: 150,
      priority: 'medium', tag: '学习', targetPomodoros: 2, completedPomodoros: 0, focusedSeconds: 0
    },
    {
      id: 'done1', title: '晨间回顾', done: true, createdAt: 50,
      priority: 'medium', tag: '生活', targetPomodoros: 1, completedPomodoros: 1, focusedSeconds: 1500, updatedAt: 300
    }
  ];

  eq(countUndoneTodos(sample), 3, 'undone count is 3');
  eq(countHighTodos(sample), 1, 'high priority undone count is 1');
  eq(countDoneTodos(sample), 1, 'done count is 1');

  const sorted = sortTodos(sample);
  eq(sorted.map((t: TodoItem) => t.id), ['high1', 'med1', 'low1', 'done1'], 'sorts by priority then createdAt, done last');

  const activeFirst = sortTodos(sample, 'low1');
  eq(activeFirst[0].id, 'low1', 'activeTodoId floats to top of undone list');

  eq(filterTodos(sample, 'high').map((t: TodoItem) => t.id), ['high1'], 'filters high priority undone todos');
  eq(filterTodos(sample, 'done').map((t: TodoItem) => t.id), ['done1'], 'filters completed todos');

  // Crediting focus session onto bound Todo
  const credited = creditTodoFocus(sample, 'high1', 1500, true, 5000);
  const updatedHigh = credited.find((t: TodoItem) => t.id === 'high1')!;
  eq(updatedHigh.completedPomodoros, 2, 'increments completedPomodoros on completed session');
  eq(updatedHigh.focusedSeconds, 3000, 'accumulates focusedSeconds');
  eq(updatedHigh.updatedAt, 5000, 'updates timestamp');

  // Multi-device smart merge
  const remote: TodoItem[] = [
    {
      id: 'high1', title: '完成架构设计终稿', done: false, createdAt: 200,
      priority: 'high', tag: '工作', targetPomodoros: 4, completedPomodoros: 3, focusedSeconds: 4500, updatedAt: 8000
    },
    {
      id: 'new_remote', title: '同步过来的新任务', done: false, createdAt: 6000,
      priority: 'medium', tag: '创作', targetPomodoros: 2, completedPomodoros: 0, focusedSeconds: 0, updatedAt: 6000
    }
  ];
  const merged = mergeTodoLists(credited, remote);
  eq(merged.length, 5, 'deduplicates existing IDs and adds new remote todos');
  const mergedHigh = merged.find((t: TodoItem) => t.id === 'high1')!;
  eq(mergedHigh.title, '完成架构设计终稿', 'keeps newer title from remote');
  eq(mergedHigh.completedPomodoros, 3, 'keeps max completedPomodoros');
  eq(mergedHigh.focusedSeconds, 4500, 'keeps max focusedSeconds');
});
