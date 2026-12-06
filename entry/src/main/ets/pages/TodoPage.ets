import { AppTopBar, ChoiceChip, ConfirmDialog, ModalOverlay, PageShell, ToastHost, ToastQueue } from 'core-shell';
import { AppStore } from '../services/AppStore';
import { TodoItem, TodoPriority } from '../data/Types';
import { clampTargetPomodoros, countDoneTodos, priorityLabel } from '../model/TodoLogic';
import { TodoSheet } from '../sheets/TodoSheet';
import { LengthMetrics } from '@kit.ArkUI';

const EDIT_PRIORITIES: TodoPriority[] = ['high', 'medium', 'low'];

/** 今日待办独立二级页：避让状态栏与底部导航条，承载行内编辑浮层与删除确认框。 */
@ComponentV2
export struct TodoPage {
  @Param store: AppStore = AppStore.getInstance();

  @Local editingItem: TodoItem | null = null;
  @Local editTitle: string = '';
  @Local editPriority: TodoPriority = 'medium';
  @Local editTag: string = '';
  @Local editTarget: number = 1;
  @Local editNote: string = '';

  @Local deletingItem: TodoItem | null = null;
  @Local confirmClearDone: boolean = false;

  private openEdit(item: TodoItem): void {
    this.editingItem = item;
    this.editTitle = item.title;
    this.editPriority = item.priority;
    this.editTag = item.tag;
    this.editTarget = item.targetPomodoros;
    this.editNote = item.note ?? '';
  }

  private saveEdit(): void {
    const target: TodoItem | null = this.editingItem;
    if (!target) {
      return;
    }
    const err: string | null = this.store.updateTodo(
      target.id,
      this.editTitle,
      this.editPriority,
      this.editTag,
      this.editTarget,
      this.editNote
    );
    if (err) {
      ToastQueue.show(err);
      return;
    }
    this.editingItem = null;
    ToastQueue.show('已更新待办');
  }

  build() {
    Stack() {
      Column() {
        AppTopBar({
          title: '今日待办',
          onBack: (): void => {
            this.store.pathStack.pop();
          }
        })
        PageShell({ maxWidth: 720 }) {
          Scroll() {
            TodoSheet({
              store: this.store,
              onRequestEdit: (item: TodoItem): void => this.openEdit(item),
              onRequestDelete: (item: TodoItem): void => {
                this.deletingItem = item;
              },
              onRequestClearDone: (): void => {
                this.confirmClearDone = true;
              }
            })
          }
          .width('100%')
          .height('100%')
          .align(Alignment.TopStart)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
        }
      }
      .width('100%')
      .height('100%')
      .padding({ top: this.store.topInsetVp, bottom: this.store.bottomInsetVp })
      .backgroundColor($r('app.color.bg_primary'))

      // 待办编辑浮层
      ModalOverlay({
        show: this.editingItem !== null,
        onClose: (): void => {
          this.editingItem = null;
        }
      }) {
        Column({ space: 12 }) {
          Text('编辑待办')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.ink_primary'))
            .width('100%')

          TextInput({ text: this.editTitle, placeholder: '待办标题' })
            .width('100%')
            .height(44)
            .fontSize(15)
            .fontColor($r('app.color.ink_primary'))
            .placeholderColor($r('app.color.ink_secondary'))
            .caretColor($r('app.color.accent_text'))
            .backgroundColor($r('app.color.bg_primary'))
            .border({ width: 1, color: $r('app.color.field_border') })
            .borderRadius(12)
            .onChange((v: string): void => {
              this.editTitle = v;
            })

          Row({ space: 8 }) {
            ForEach(EDIT_PRIORITIES, (p: TodoPriority) => {
              ChoiceChip({
                label: priorityLabel(p),
                selected: this.editPriority === p,
                onSelect: (): void => {
                  this.editPriority = p;
                }
              })
            }, (p: TodoPriority): string => `ep_${p}`)
            Blank()
            Button('-')
              .width(44)
              .height(44)
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.ink_primary'))
              .backgroundColor($r('app.color.bg_primary'))
              .border({ width: 1, color: $r('app.color.field_border') })
              .borderRadius(12)
              .onClick((): void => {
                this.editTarget = clampTargetPomodoros(this.editTarget - 1);
              })
            Text(`${this.editTarget} 🍅`)
              .fontSize(13)
              .fontColor($r('app.color.ink_primary'))
              .width(42)
              .textAlign(TextAlign.Center)
            Button('+')
              .width(44)
              .height(44)
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.ink_primary'))
              .backgroundColor($r('app.color.bg_primary'))
              .border({ width: 1, color: $r('app.color.field_border') })
              .borderRadius(12)
              .onClick((): void => {
                this.editTarget = clampTargetPomodoros(this.editTarget + 1);
              })
          }
          .width('100%')

          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
            ForEach(this.store.allTags, (tag: string) => {
              ChoiceChip({
                label: tag,
                selected: this.editTag === tag,
                onSelect: (): void => {
                  this.editTag = tag;
                }
              })
            }, (tag: string): string => `et_${tag}`)
          }
          .width('100%')

          TextInput({ text: this.editNote, placeholder: '备注 / 子目标（可选）' })
            .width('100%')
            .height(44)
            .fontSize(14)
            .fontColor($r('app.color.ink_primary'))
            .placeholderColor($r('app.color.ink_secondary'))
            .caretColor($r('app.color.accent_text'))
            .backgroundColor($r('app.color.bg_primary'))
            .border({ width: 1, color: $r('app.color.field_border') })
            .borderRadius(12)
            .onChange((v: string): void => {
              this.editNote = v;
            })

          Row({ space: 12 }) {
            Button('取消')
              .layoutWeight(1)
              .height(44)
              .fontSize(15)
              .fontColor($r('app.color.ink_primary'))
              .backgroundColor($r('app.color.bg_primary'))
              .border({ width: 1, color: $r('app.color.field_border') })
              .borderRadius(14)
              .onClick((): void => {
                this.editingItem = null;
              })
            Button('保存')
              .layoutWeight(1)
              .height(44)
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .backgroundColor($r('app.color.accent_strong'))
              .borderRadius(14)
              .onClick((): void => this.saveEdit())
          }
          .width('100%')
          .margin({ top: 4 })
        }
        .width('100%')
      }

      // 删除已有专注进度的待办确认
      ConfirmDialog({
        show: this.deletingItem !== null,
        title: '删除这条待办？',
        message: this.deletingItem
          ? `「${this.deletingItem.title}」已累计 ${this.deletingItem.completedPomodoros} 轮番茄与 ${Math.floor(this.deletingItem.focusedSeconds / 60)} 分钟进度。删除待办不会影响历史专注记录。`
          : '',
        confirmLabel: '删除',
        danger: true,
        onCancel: (): void => {
          this.deletingItem = null;
        },
        onConfirm: (): void => {
          if (this.deletingItem) {
            this.store.removeTodo(this.deletingItem.id);
            this.deletingItem = null;
            ToastQueue.show('已删除待办');
          }
        }
      })

      // 清理已完成确认
      ConfirmDialog({
        show: this.confirmClearDone,
        title: '清理全部已完成待办？',
        message: `将移除当前 ${countDoneTodos(this.store.todos)} 条已完成的事项，已入库的专注统计不受影响。`,
        confirmLabel: '清理',
        danger: true,
        onCancel: (): void => {
          this.confirmClearDone = false;
        },
        onConfirm: (): void => {
          this.confirmClearDone = false;
          this.store.clearDoneTodos();
          ToastQueue.show('已清理已完成事项');
        }
      })

      ToastHost()
    }
    .width('100%')
    .height('100%')
  }
}
