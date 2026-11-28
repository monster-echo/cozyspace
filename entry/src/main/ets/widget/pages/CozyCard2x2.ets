const cardStorage2x2 = new LocalStorage();

/**
 * 2×2「今日专注」卡片：今日分钟数 + 上次场景的一张小插画。
 * 点整张卡回到 App 并直接开始专注（menuCode = focusNow）。
 * 数据全部来自 FormBindingData 注入，卡片自己不读数据库、不起音频。
 */
@Entry(cardStorage2x2)
@Component
struct CozyCard2x2 {
  @LocalStorageProp('hasToday') hasToday: boolean = false;
  @LocalStorageProp('todayMinutes') todayMinutes: number = 0;
  @LocalStorageProp('streakDays') streakDays: number = 0;
  @LocalStorageProp('sceneName') sceneName: string = '雨夜书房';
  @LocalStorageProp('phaseName') phaseName: string = '夜晚';
  @LocalStorageProp('focusing') focusing: boolean = false;
  @LocalStorageProp('hint') hint: string = '点按开始专注';

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Image($r('app.media.card_scene'))
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Cover)
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({
          angle: 180,
          colors: [['#33000000', 0], ['#660B0E18', 0.5], ['#E60B0E18', 1]]
        })
      Column({ space: 2 }) {
        Row() {
          Text('今日专注')
            .fontSize(13)
            .fontColor('#E6E1F2')
          Blank()
          if (this.streakDays > 0) {
            Text(`连续 ${this.streakDays} 天`)
              .fontSize(12)
              .fontColor('#D8D2EA')
          }
        }
        .width('100%')

        Row({ space: 4 }) {
          Text(`${this.todayMinutes}`)
            .fontSize(38)
            .fontWeight(FontWeight.Bold)
            .fontColor('#F8F6FC')
            .fontFeature('tnum')
          Text('分钟')
            .fontSize(13)
            .fontColor('#D8D2EA')
            .margin({ bottom: 6 })
        }
        .width('100%')
        .alignItems(VerticalAlign.Bottom)

        Blank()

        Text(`${this.sceneName} · ${this.phaseName}`)
          .fontSize(12)
          .fontColor('#C9C3D8')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Text(this.focusing ? '专注中 · 点按回到计时' : this.hint)
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor('#C9BDF5')
          .maxLines(1)
          .width('100%')
      }
      .width('100%')
      .height('100%')
      .padding(16)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .borderRadius(24)
    .clip(true)
    .onClick(() => {
      postCardAction(this, {
        action: 'router',
        abilityName: 'EntryAbility',
        params: { menuCode: 'focusNow' }
      });
    })
  }
}
