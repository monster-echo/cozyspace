import { TodoItem } from '../data/Types';
import { AppStore } from '../services/AppStore';
import { IconGlyph } from '../components/CozyControls';

/** P5 今日轻待办：只管今天最重要的几件事。勾选有轻响，已完成的折到底部，跨天自动清理。 */
@ComponentV2
export struct TodoSheet {
  @Param store: AppStore = AppStore.getInstance();
  @Local draft: string = '';

  private undone(): TodoItem[] {
    const list: TodoItem[] = [];
    for (let i = 0; i < this.store.todos.length; i++) {
      if (!this.store.todos[i].done) {
        list.push(this.store.todos[i]);
      }
    }
    return list;
  }

  private done(): TodoItem[] {
    const list: TodoItem[] = [];
    for (let i = 0; i < this.store.todos.length; i++) {
      if (this.store.todos[i].done) {
        list.push(this.store.todos[i]);
      }
    }
    return list;
  }

  private add(): void {
    if (this.draft.trim().length === 0) {
      return;
    }
    if (this.undone().length >= 5) {
      return;
    }
    this.store.addTodo(this.draft);
    this.draft = '';
  }

  @Builder
  todoRow(item: TodoItem) {
    Row({ space: 12 }) {
      Button({ type: ButtonType.Circle }) {
        IconGlyph({
          name: item.done ? $r('sys.symbol.checkmark_circle_fill') : $r('sys.symbol.checkmark_circle'),
          glyphSize: 24,
          color: item.done ? $r('app.color.accent') : $r('app.color.ink_secondary')
        })
      }
      .width(36)
      .height(36)
      .backgroundColor(Color.Transparent)
      .accessibilityText(item.done ? `「${item.title}」已完成，点按取消` : `完成「${item.title}」`)
      .onClick((): void => this.store.toggleTodo(item.id))

      Text(item.title)
        .fontSize(16)
        .fontColor(item.done ? $r('app.color.ink_secondary') : $r('app.color.ink_primary'))
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .decoration({ type: item.done ? TextDecorationType.LineThrough : TextDecorationType.None })
        .layoutWeight(1)

      Image($r('app.media.ic_shell_close'))
        .width(16)
        .height(16)
        .fillColor($r('app.color.ink_secondary'))
        .padding(6)
        .accessibilityText(`删除「${item.title}」`)
        .onClick((): void => this.store.removeTodo(item.id))
    }
    .width('100%')
    .constraintSize({ minHeight: 52 })
    .padding({ left: 14, right: 10 })
    .borderRadius(14)
    .backgroundColor($r('app.color.bg_card'))
    .border({ width: 1, color: $r('app.color.line') })
  }

  build() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        TextInput({ text: this.draft, placeholder: '写下一件今天想完成的事…' })
          .layoutWeight(1)
          .height(44)
          .fontSize(15)
          .borderRadius(14)
          .backgroundColor($r('app.color.bg_card'))
          .border({ width: 1, color: $r('app.color.line') })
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
      .padding({ left: 16, right: 16 })

      Text(this.undone().length >= 5 ? '今天的 5 件事已经排满，先做完再添吧' : `今天还有 ${this.undone().length} 件事 · 建议只排最重要的 3~5 件`)
        .fontSize(12)
        .fontColor($r('app.color.ink_secondary'))
        .width('100%')
        .padding({ left: 18, right: 16 })

      if (this.store.todos.length === 0) {
        Column({ space: 6 }) {
          Text('清单是空的')
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ink_primary'))
          Text('不着急，想到什么再写下来')
            .fontSize(13)
            .fontColor($r('app.color.ink_secondary'))
        }
        .width('100%')
        .padding({ top: 28, bottom: 28 })
      } else {
        Column({ space: 8 }) {
          ForEach(this.undone(), (item: TodoItem) => {
            this.todoRow(item)
          }, (item: TodoItem): string => `${item.id}_${item.done}`)
        }
        .width('100%')
        .padding({ left: 16, right: 16 })

        if (this.done().length > 0) {
          Row() {
            Text(`已完成 ${this.done().length} 件`)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.ink_secondary'))
            Blank()
            Text('清理已完成')
              .fontSize(13)
              .fontColor($r('app.color.accent_text'))
              .padding(6)
              .onClick((): void => this.store.clearDoneTodos())
          }
          .width('100%')
          .padding({ left: 18, right: 12 })
          Column({ space: 8 }) {
            ForEach(this.done(), (item: TodoItem) => {
              this.todoRow(item)
            }, (item: TodoItem): string => `${item.id}_${item.done}`)
          }
          .width('100%')
          .padding({ left: 16, right: 16 })
          .opacity(0.72)
        }
      }
      Blank().height(16)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
