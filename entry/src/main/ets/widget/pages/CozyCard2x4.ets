const cardStorage2x4 = new LocalStorage();

/**
 * 2×4「自习桌台」桌面卡片：
 * 左侧展示今日专注时长、连续陪伴天数、场景氛围与「开始专注」快捷动作（menuCode = focusNow）；
 * 右侧展示当前关联任务或前 2 条未完成待办与「查看待办」快捷动作（menuCode = openTodo）。
 */
@Entry(cardStorage2x4)
@Component
struct CozyCard2x4 {
  @LocalStorageProp('hasToday') hasToday: boolean = false;
  @LocalStorageProp('todayMinutes') todayMinutes: number = 0;
  @LocalStorageProp('streakDays') streakDays: number = 0;
  @LocalStorageProp('sceneName') sceneName: string = '雨夜书房';
  @LocalStorageProp('sceneTint') sceneTint: string = '#2B3350';
  @LocalStorageProp('phaseName') phaseName: string = '夜晚';
  @LocalStorageProp('focusing') focusing: boolean = false;
  @LocalStorageProp('activeTodoTitle') activeTodoTitle: string = '';
  @LocalStorageProp('todo1') todo1: string = '';
  @LocalStorageProp('todo2') todo2: string = '';
  @LocalStorageProp('undoneCount') undoneCount: number = 0;

  private launchApp(code: string): void {
    postCardAction(this, {
      action: 'router',
      abilityName: 'EntryAbility',
      params: { menuCode: code }
    });
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({ angle: 135, colors: [[this.sceneTint, 0], ['#0B0E18', 1]] })

      Column()
        .width('100%')
        .height('100%')
        .linearGradient({
          angle: 180,
          colors: [['#A60B0E18', 0], ['#D90B0E18', 0.6], ['#F20B0E18', 1]]
        })

      Row({ space: 14 }) {
        // 左半：今日专注统计 + 开始专注
        Column({ space: 4 }) {
          Row() {
            Text('今日专注')
              .fontSize(12)
              .fontColor('#E6E1F2')
            Blank()
            if (this.streakDays > 0) {
              Text(`连续 ${this.streakDays} 天`)
                .fontSize(11)
                .fontColor('#D8D2EA')
            }
          }
          .width('100%')

          Row({ space: 4 }) {
            Text(`${this.todayMinutes}`)
              .fontSize(34)
              .fontWeight(FontWeight.Bold)
              .fontColor('#F8F6FC')
              .fontFeature('tnum')
            Text('分钟')
              .fontSize(12)
              .fontColor('#D8D2EA')
              .margin({ bottom: 5 })
          }
          .width('100%')
          .alignItems(VerticalAlign.Bottom)

          if (this.sceneName.length > 0) {
            Text(this.phaseName.length > 0 ? `${this.sceneName} · ${this.phaseName}` : this.sceneName)
              .fontSize(11)
              .fontColor('#C9C3D8')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
          }

          Blank()

          Button(this.focusing ? '回到专注' : '开始专注')
            .width('100%')
            .height(34)
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .backgroundColor('#6F62C4')
            .borderRadius(17)
            .onClick(() => {
              this.launchApp('focusNow');
            })
        }
        .layoutWeight(1)
        .height('100%')
        .alignItems(HorizontalAlign.Start)

        Divider()
          .vertical(true)
          .height('86%')
          .color('#29FFFFFF')
          .strokeWidth(1)

        // 右半：前 2 条未完成待办 / 当前任务 + 查看待办
        Column({ space: 6 }) {
          Row() {
            Text(this.activeTodoTitle.length > 0 ? '当前任务' : '今日待办')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor('#E6E1F2')
            Blank()
            if (this.undoneCount > 0) {
              Text(`待完成 ${this.undoneCount}`)
                .fontSize(11)
                .fontColor('#C9BDF5')
            }
          }
          .width('100%')

          if (this.todo1.length > 0) {
            Row({ space: 6 }) {
              Text(this.activeTodoTitle.length > 0 && this.activeTodoTitle === this.todo1 ? '●' : '○')
                .fontSize(11)
                .fontColor('#A79CF0')
              Text(this.todo1)
                .fontSize(12)
                .fontColor('#F8F6FC')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
            }
            .width('100%')
          } else {
            Text('清单已清空，写下一件今天想完成的事吧')
              .fontSize(12)
              .lineHeight(17)
              .fontColor('#C9C3D8')
              .maxLines(2)
              .width('100%')
          }

          if (this.todo2.length > 0) {
            Row({ space: 6 }) {
              Text('○')
                .fontSize(11)
                .fontColor('#C9C3D8')
              Text(this.todo2)
                .fontSize(12)
                .fontColor('#E6E1F2')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
            }
            .width('100%')
          }

          Blank()

          Button('查看待办')
            .width('100%')
            .height(34)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor('#F5F2FB')
            .backgroundColor('#33FFFFFF')
            .borderRadius(17)
            .onClick(() => {
              this.launchApp('openTodo');
            })
        }
        .layoutWeight(1.15)
        .height('100%')
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .height('100%')
      .padding(14)
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height('100%')
    .borderRadius(24)
    .clip(true)
  }
}
