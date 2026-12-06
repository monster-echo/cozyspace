import { TodoFilter, TodoItem, TodoPriority } from '../data/Types';
import {
  clampTargetPomodoros,
  countDoneTodos,
  countHighTodos,
  countUndoneTodos,
  filterTodos,
  priorityLabel
} from '../model/TodoLogic';
import { AppStore } from '../services/AppStore';
import { IconGlyph } from '../components/CozyControls';
import { ChoiceChip, ToastQueue } from 'core-shell';
import { formatDuration } from '../common/Format';
import { LengthMetrics } from '@kit.ArkUI';

const PRIORITIES: TodoPriority[] = ['high', 'medium', 'low'];

/** P5 任务驱动的番茄待办列表：筛选、优先级、目标番茄步进、一键关联专注、行内编辑与安全删除。 */
@ComponentV2
export struct TodoSheet {
  @Param store: AppStore = AppStore.getInstance();
  @Event onRequestEdit: (item: TodoItem) => void = () => {};
  @Event onRequestDelete: (item: TodoItem) => void = () => {};
  @Event onRequestClearDone: () => void = () => {};

  @Local draft: string = '';
  @Local draftPriority: TodoPriority = 'medium';
  @Local draftTag: string = '学习';
  @Local draftTarget: number = 1;
  @Local draftNote: string = '';
  @Local showAdvanced: boolean = false;
  @Local filter: TodoFilter = 'undone';

  private visibleTodos(): TodoItem[] {
    return filterTodos(this.store.todos, this.filter, this.store.activeTodoId);
  }

  private add(): void {
    const err: string | null = this.store.addTodoItem(
      this.draft,
      this.draftPriority,
      this.draftTag,
      this.draftTarget,
      this.draftNote
    );
    if (err) {
      ToastQueue.show(err);
      return;
    }
    this.draft = '';
    this.draftNote = '';
    this.draftTarget = 1;
    if (this.filter === 'done') {
      this.filter = 'undone';
    }
    ToastQueue.show('已添加待办');
  }

  private priorityColor(p: TodoPriority): ResourceColor {
    if (p === 'high') {
      return $r('app.color.prio_high');
    }
    if (p === 'low') {
      return $r('app.color.prio_low');
    }
    return $r('app.color.prio_med');
  }

  private handleDeleteTap(item: TodoItem): void {
    if (item.focusedSeconds > 0 || item.completedPomodoros > 0) {
      this.onRequestDelete(item);
      return;
    }
    this.store.removeTodo(item.id);
    ToastQueue.show('已移除待办');
  }

  @Builder
  composerCard() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        TextInput({ text: this.draft, placeholder: '写下一件想专注完成的事…' })
          .layoutWeight(1)
          .height(44)
          .fontSize(15)
          .fontColor($r('app.color.ink_primary'))
          .placeholderColor($r('app.color.ink_secondary'))
          .caretColor($r('app.color.accent_text'))
          .borderRadius(14)
          .backgroundColor($r('app.color.bg_primary'))
          .border({ width: 1, color: $r('app.color.field_border') })
          .enterKeyType(EnterKeyType.Done)
          .defaultFocus(false)
          .onChange((value: string): void => {
            this.draft = value;
          })
          .onSubmit((): void => this.add())
        Button('添加')
          .height(44)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
          .backgroundColor($r('app.color.accent_strong'))
          .borderRadius(14)
          .onClick((): void => this.add())
      }
      .width('100%')

      Row({ space: 8 }) {
        ForEach(PRIORITIES, (p: TodoPriority) => {
          ChoiceChip({
            label: priorityLabel(p),
            selected: this.draftPriority === p,
            onSelect: (): void => {
              this.draftPriority = p;
            }
          })
        }, (p: TodoPriority): string => p)

        Blank()

        Row({ space: 4 }) {
          Button('-')
            .width(44)
            .height(44)
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.ink_primary'))
            .backgroundColor($r('app.color.bg_primary'))
            .border({ width: 1, color: $r('app.color.field_border') })
            .borderRadius(12)
            .accessibilityText('减少目标番茄数')
            .onClick((): void => {
              this.draftTarget = clampTargetPomodoros(this.draftTarget - 1);
            })
          Text(`${this.draftTarget} 🍅`)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ink_primary'))
            .width(44)
            .textAlign(TextAlign.Center)
            .fontFeature('tnum')
          Button('+')
            .width(44)
            .height(44)
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.ink_primary'))
            .backgroundColor($r('app.color.bg_primary'))
            .border({ width: 1, color: $r('app.color.field_border') })
            .borderRadius(12)
            .accessibilityText('增加目标番茄数')
            .onClick((): void => {
              this.draftTarget = clampTargetPomodoros(this.draftTarget + 1);
            })
        }
      }
      .width('100%')

      Row() {
        Text(`标签：${this.draftTag || '不限'}`)
          .fontSize(13)
          .fontColor($r('app.color.ink_secondary'))
        Blank()
        Text(this.showAdvanced ? '收起标签与备注' : '选标签 / 添备注')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.accent_text'))
          .height(36)
          .onClick((): void => {
            this.showAdvanced = !this.showAdvanced;
          })
      }
      .width('100%')

      if (this.showAdvanced) {
        Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
          ForEach(this.store.allTags, (tag: string) => {
            ChoiceChip({
              label: tag,
              selected: this.draftTag === tag,
              onSelect: (): void => {
                this.draftTag = tag;
              }
            })
          }, (tag: string): string => `dt_${tag}`)
        }
        .width('100%')

        TextInput({ text: this.draftNote, placeholder: '子目标或简短备注（可选）…' })
          .width('100%')
          .height(44)
          .fontSize(14)
          .fontColor($r('app.color.ink_primary'))
          .placeholderColor($r('app.color.ink_secondary'))
          .caretColor($r('app.color.accent_text'))
          .borderRadius(12)
          .backgroundColor($r('app.color.bg_primary'))
          .border({ width: 1, color: $r('app.color.field_border') })
          .onChange((v: string): void => {
            this.draftNote = v;
          })
      }
    }
    .width('100%')
    .padding(14)
    .borderRadius(18)
    .backgroundColor($r('app.color.bg_card'))
    .border({ width: 1, color: $r('app.color.line') })
  }

  @Builder
  todoRow(item: TodoItem) {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Button({ type: ButtonType.Circle }) {
          IconGlyph({
            name: item.done ? $r('sys.symbol.checkmark_circle_fill') : $r('sys.symbol.checkmark_circle'),
            glyphSize: 24,
            color: item.done ? $r('app.color.accent_text') : $r('app.color.ink_secondary')
          })
        }
        .width(44)
        .height(44)
        .backgroundColor(Color.Transparent)
        .accessibilityText(item.done ? `「${item.title}」已完成，点按取消` : `完成「${item.title}」`)
        .onClick((): void => this.store.toggleTodo(item.id))

        Column({ space: 4 }) {
          Row({ space: 6 }) {
            if (!item.done && item.priority !== 'medium') {
              Text(priorityLabel(item.priority))
                .fontSize(11)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.priorityColor(item.priority))
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .borderRadius(6)
                .backgroundColor($r('app.color.bg_primary'))
            }
            if (!item.done && this.store.activeTodoId === item.id) {
              Text('当前专注')
                .fontSize(11)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.accent_text'))
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .borderRadius(6)
                .backgroundColor($r('app.color.accent_soft'))
            }
            Text(item.title)
              .fontSize(16)
              .fontWeight(item.done ? FontWeight.Regular : FontWeight.Medium)
              .fontColor(item.done ? $r('app.color.ink_secondary') : $r('app.color.ink_primary'))
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .decoration({ type: item.done ? TextDecorationType.LineThrough : TextDecorationType.None })
              .layoutWeight(1)
          }
          .width('100%')

          Row({ space: 8 }) {
            if (item.tag.length > 0) {
              Text(`#${item.tag}`)
                .fontSize(12)
                .fontColor($r('app.color.accent_text'))
            }
            Text(`🍅 ${item.completedPomodoros}/${item.targetPomodoros}`)
              .fontSize(12)
              .fontColor($r('app.color.ink_secondary'))
              .fontFeature('tnum')
            if (item.focusedSeconds >= 60) {
              Text(`已专注 ${formatDuration(item.focusedSeconds)}`)
                .fontSize(12)
                .fontColor($r('app.color.ink_secondary'))
            }
          }
          .width('100%')

          if (item.note && item.note.length > 0) {
            Text(item.note)
              .fontSize(12)
              .lineHeight(18)
              .fontColor($r('app.color.ink_secondary'))
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        .onClick((): void => this.onRequestEdit(item))

        if (!item.done) {
          Button('专注')
            .height(44)
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor(Color.White)
            .backgroundColor($r('app.color.accent_strong'))
            .borderRadius(14)
            .padding({ left: 12, right: 12 })
            .accessibilityText(`开始专注「${item.title}」`)
            .onClick((): void => this.store.focusOnTodo(item.id))
        }

        Button({ type: ButtonType.Circle }) {
          Image($r('app.media.ic_shell_edit'))
            .width(16)
            .height(16)
            .fillColor($r('app.color.ink_secondary'))
        }
        .width(44)
        .height(44)
        .backgroundColor(Color.Transparent)
        .accessibilityText(`编辑「${item.title}」`)
        .onClick((): void => this.onRequestEdit(item))

        Button({ type: ButtonType.Circle }) {
          Image($r('app.media.ic_shell_close'))
            .width(16)
            .height(16)
            .fillColor($r('app.color.ink_secondary'))
        }
        .width(44)
        .height(44)
        .backgroundColor(Color.Transparent)
        .accessibilityText(`删除「${item.title}」`)
        .onClick((): void => this.handleDeleteTap(item))
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ left: 8, right: 6, top: 10, bottom: 10 })
    .borderRadius(16)
    .backgroundColor($r('app.color.bg_card'))
    .border({
      width: !item.done && this.store.activeTodoId === item.id ? 1.5 : 1,
      color: !item.done && this.store.activeTodoId === item.id ? $r('app.color.accent_strong') : $r('app.color.line')
    })
  }

  build() {
    Column({ space: 12 }) {
      this.composerCard()

      // 筛选胶囊条 + 清理已完成
      Row({ space: 8 }) {
        ChoiceChip({
          label: `待办 ${countUndoneTodos(this.store.todos)}`,
          selected: this.filter === 'undone',
          onSelect: (): void => {
            this.filter = 'undone';
          }
        })
        ChoiceChip({
          label: `高优 ${countHighTodos(this.store.todos)}`,
          selected: this.filter === 'high',
          onSelect: (): void => {
            this.filter = 'high';
          }
        })
        ChoiceChip({
          label: `已完成 ${countDoneTodos(this.store.todos)}`,
          selected: this.filter === 'done',
          onSelect: (): void => {
            this.filter = 'done';
          }
        })
        Blank()
        if (countDoneTodos(this.store.todos) > 0) {
          Button('清理已完成')
            .height(44)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.danger'))
            .backgroundColor(Color.Transparent)
            .padding({ left: 8, right: 8 })
            .onClick((): void => this.onRequestClearDone())
        }
      }
      .width('100%')

      if (this.visibleTodos().length === 0) {
        Column({ space: 6 }) {
          Text(this.filter === 'done'
            ? '还没有已完成的事项'
            : (this.filter === 'high' ? '当前没有高优先级待办' : '待办清单是空的'))
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ink_primary'))
          Text(this.filter === 'done'
            ? '挑一件待办点「专注」，完成后会自动汇总到这里'
            : '写下想做的事，点右侧「专注」即可回书房开始计时')
            .fontSize(13)
            .fontColor($r('app.color.ink_secondary'))
            .textAlign(TextAlign.Center)
        }
        .width('100%')
        .padding({ top: 32, bottom: 32 })
      } else {
        Column({ space: 8 }) {
          ForEach(this.visibleTodos(), (item: TodoItem) => {
            this.todoRow(item)
          }, (item: TodoItem): string =>
            `${item.id}_${item.done}_${item.priority}_${item.tag}_${item.targetPomodoros}_${item.completedPomodoros}_${item.focusedSeconds}_${item.updatedAt ?? 0}`)
        }
        .width('100%')
      }

      Blank().height(16)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 4 })
    .alignItems(HorizontalAlign.Start)
  }
}
