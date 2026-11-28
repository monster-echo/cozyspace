import { common } from '@kit.AbilityKit';
import { bundleManager } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { AppTopBar, ConfirmDialog, ModalOverlay, SectionTitle, SettingsGroup, SettingsRow, ThemeManager, ToastQueue } from 'core-shell';
import { ThemeMode } from 'core-shell';
import { AppStore } from '../services/AppStore';
import { BackupBundle } from '../data/BackupCodec';
import { MotionMode } from '../data/Types';
import { IconGlyph } from '../components/CozyControls';

const THEMES: ThemeMode[] = ['system', 'light', 'dark'];
const THEME_NAMES: string[] = ['跟随系统', '浅色', '深色'];
const MOTIONS: MotionMode[] = ['system', 'on', 'off'];
const MOTION_NAMES: string[] = ['跟随系统', '开启动效', '省电（静止）'];
const SUPPORT_EMAIL: string = 'hello@zhongbei.tech';

/** P7 设置：Pro 状态卡、偏好、数据自主、关于。结构遵循统一设计规范 §4.1 的固定顺序。 */
@ComponentV2
export struct SettingsPage {
  @Param store: AppStore = AppStore.getInstance();
  @Local version: string = '';
  @Local confirmClear: boolean = false;
  @Local pendingRestore: BackupBundle | null = null;
  @Local restoring: boolean = false;

  aboutToAppear(): void {
    bundleManager.getBundleInfoForSelf(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT).then((info) => {
      this.version = info.versionName;
    }).catch((e: BusinessError): void => {
      this.version = '';
    });
  }

  private hostContext(): common.UIAbilityContext | null {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private cycleTheme(): void {
    const next: ThemeMode = THEMES[(THEMES.indexOf(this.store.themeMode) + 1) % THEMES.length];
    this.store.setThemeMode(next);
    ThemeManager.applyMode(next);
  }

  private cycleMotion(): void {
    const next: MotionMode = MOTIONS[(MOTIONS.indexOf(this.store.motionMode) + 1) % MOTIONS.length];
    this.store.setMotionMode(next);
  }

  private async exportBackup(): Promise<void> {
    const ctx: common.UIAbilityContext | null = this.hostContext();
    if (!ctx) {
      return;
    }
    try {
      ToastQueue.show(await this.store.exportBackup(ctx));
    } catch (e) {
      ToastQueue.show('导出没有完成，请再试一次');
    }
  }

  private async pickBackup(): Promise<void> {
    const ctx: common.UIAbilityContext | null = this.hostContext();
    if (!ctx) {
      return;
    }
    try {
      const bundle: BackupBundle | null = await this.store.pickBackup(ctx);
      if (bundle) {
        this.pendingRestore = bundle;
      } else if (bundle === null) {
        ToastQueue.show('没有识别到有效的治愈空间备份');
      }
    } catch (e) {
      // 用户在系统选择器里取消时会走到这里，不必提示
    }
  }

  private async restore(merge: boolean): Promise<void> {
    const bundle: BackupBundle | null = this.pendingRestore;
    if (!bundle) {
      return;
    }
    this.restoring = true;
    try {
      ToastQueue.show(await this.store.restoreBackup(bundle, merge));
    } catch (e) {
      ToastQueue.show('恢复没有完成，请再试一次');
    }
    this.restoring = false;
    this.pendingRestore = null;
  }

  private async clearRecords(): Promise<void> {
    this.confirmClear = false;
    await this.store.db.clearAll();
    await this.store.refreshStats();
    ToastQueue.show('已清除全部专注记录');
  }

  private legalParam(doc: string): LegalParams {
    return new LegalParams(doc);
  }

  build() {
    Stack() {
      Column() {
        AppTopBar({ title: '设置', onBack: (): void => {
    this.store.pathStack.pop();
  } })
        Scroll() {
          Column({ space: 14 }) {
            // Pro 状态卡
            if (this.store.isPro) {
              Row({ space: 10 }) {
                IconGlyph({ name: $r('sys.symbol.crown_fill'), glyphSize: 24, color: $r('app.color.pro_gold') })
                Column({ space: 3 }) {
                  Text('已解锁 Pro · 感谢支持')
                    .fontSize(16)
                    .fontWeight(FontWeight.Bold)
                    .fontColor($r('app.color.ink_primary'))
                  Text('全部场景、声音与摆件都已打开')
                    .fontSize(12)
                    .fontColor($r('app.color.ink_secondary'))
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
              }
              .width('100%')
              .padding(16)
              .borderRadius(20)
              .backgroundColor($r('app.color.bg_card'))
              .border({ width: 1, color: '#C9922E' })
            } else {
              Row({ space: 10 }) {
                IconGlyph({ name: $r('sys.symbol.crown'), glyphSize: 26, color: $r('app.color.pro_gold') })
                Column({ space: 3 }) {
                  Text('解锁 Pro · ¥28 一次买断')
                    .fontSize(16)
                    .fontWeight(FontWeight.Bold)
                    .fontColor($r('app.color.ink_primary'))
                  Text('全部场景、昼夜晴雨、全套声音与摆件')
                    .fontSize(12)
                    .fontColor($r('app.color.ink_secondary'))
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
                Image($r('app.media.ic_shell_chevron_right'))
                  .width(16)
                  .height(16)
                  .fillColor($r('app.color.ink_secondary'))
                  .accessibilityLevel('no')
              }
              .width('100%')
              .padding(16)
              .borderRadius(20)
              .backgroundColor($r('app.color.bg_card'))
              .border({ width: 1, color: '#C9922E' })
              .accessibilityText('解锁 Pro，28 元一次买断')
              .onClick((): void => this.store.openPage('pro'))
            }

            SectionTitle({ text: '偏好', inset: 16 })
            SettingsGroup() {
              SettingsRow({
                title: '外观',
                subtitle: '统计与设置页面的深浅色',
                valueText: THEME_NAMES[THEMES.indexOf(this.store.themeMode)],
                showArrow: false,
                isLast: false,
                onRowClick: (): void => this.cycleTheme()
              })
              SettingsRow({
                title: '减弱动态效果',
                subtitle: '省电模式下场景保持静止，只留高清插画',
                valueText: MOTION_NAMES[MOTIONS.indexOf(this.store.motionMode)],
                isLast: false,
                onRowClick: (): void => this.cycleMotion()
              })
              SettingsRow({
                title: '专注时屏幕常亮',
                subtitle: '架在支架上当桌面摆件时建议打开',
                showToggle: true,
                toggleOn: this.store.keepScreenOn,
                isLast: false,
                onToggle: (on: boolean): void => this.store.setKeepScreenOn(on)
              })
              SettingsRow({
                title: '完成柔和提示音',
                subtitle: '番茄钟结束、待办勾选时轻轻响一声',
                showToggle: true,
                toggleOn: this.store.chimeOn,
                isLast: true,
                onToggle: (on: boolean): void => this.store.setChimeOn(on)
              })
            }

            SectionTitle({ text: '数据自主', inset: 16 })
            SettingsGroup() {
              SettingsRow({
                title: '备份导出',
                subtitle: '专注记录、待办、混音预设、摆件与偏好，存成一个 JSON 文件',
                showArrow: true,
                isLast: false,
                onRowClick: (): void => {
                  this.exportBackup().catch((): void => {
                  });
                }
              })
              SettingsRow({
                title: '从备份恢复',
                subtitle: '选一个备份文件，预览后选择合并或覆盖',
                showArrow: true,
                isLast: false,
                onRowClick: (): void => {
                  this.pickBackup().catch((): void => {
                  });
                }
              })
              SettingsRow({
                title: '清除全部专注记录',
                subtitle: '只删记录，场景与摆件不受影响',
                danger: true,
                isLast: true,
                onRowClick: (): void => {
                  this.confirmClear = true;
                }
              })
            }

            SectionTitle({ text: '关于', inset: 16 })
            SettingsGroup() {
              SettingsRow({
                title: '联系我们',
                subtitle: SUPPORT_EMAIL,
                showArrow: true,
                isLast: false,
                onRowClick: (): void => ToastQueue.show('写信到 ' + SUPPORT_EMAIL)
              })
              SettingsRow({
                title: '隐私政策',
                subtitle: '我们收集什么、存在哪里',
                showArrow: true,
                isLast: false,
                onRowClick: (): void => this.store.openPage('legal', this.legalParam('privacy'))
              })
              SettingsRow({
                title: '用户协议',
                showArrow: true,
                isLast: false,
                onRowClick: (): void => this.store.openPage('legal', this.legalParam('agreement'))
              })
              SettingsRow({
                title: '版本',
                valueText: this.version,
                isLast: true,
                onRowClick: (): void => {
                }
              })
            }
            Text('纯单机运行 · 飞行模式可用 · 无广告无账号')
              .fontSize(12)
              .fontColor($r('app.color.ink_secondary'))
              .width('100%')
              .textAlign(TextAlign.Center)
              .margin({ top: 6 })
            Blank().height(24)
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 4 })
        }
        .layoutWeight(1)
        .width('100%')
        .align(Alignment.TopStart)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
      .width('100%')
      .height('100%')
      .padding({ top: this.store.topInsetVp })
      .backgroundColor($r('app.color.bg_primary'))

      // 恢复预览：发现多少条记录，合并还是覆盖
      ModalOverlay({ show: this.pendingRestore !== null, onClose: (): void => {
        this.pendingRestore = null;
      } }) {
        Column({ space: 14 }) {
          Text('从备份恢复')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.ink_primary'))
            .width('100%')
          if (this.pendingRestore) {
            Text(`发现 ${this.pendingRestore.sessions.length} 条专注记录、${this.pendingRestore.todos.length} 条待办、` +
              `${this.pendingRestore.presets.length} 个混音预设、${this.pendingRestore.ownedOrnaments.length} 个摆件`)
              .fontSize(14)
              .lineHeight(22)
              .fontColor($r('app.color.ink_secondary'))
              .width('100%')
          }
          Text('合并：把备份里的记录并进来，现有设置不变。\n覆盖：清空后按备份还原，现有设置会被替换。')
            .fontSize(13)
            .lineHeight(20)
            .fontColor($r('app.color.ink_secondary'))
            .width('100%')
          Row({ space: 12 }) {
            Button(this.restoring ? '处理中…' : '覆盖')
              .layoutWeight(1)
              .height(44)
              .fontSize(15)
              .fontColor($r('app.color.ink_primary'))
              .backgroundColor($r('app.color.bg_primary'))
              .borderRadius(14)
              .enabled(!this.restoring)
              .onClick((): void => {
                this.restore(false).catch((): void => {
                });
              })
            Button(this.restoring ? '处理中…' : '合并')
              .layoutWeight(1)
              .height(44)
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .backgroundColor($r('app.color.accent_strong'))
              .borderRadius(14)
              .enabled(!this.restoring)
              .onClick((): void => {
                this.restore(true).catch((): void => {
                });
              })
          }
          .width('100%')
        }
        .width('100%')
      }

      // 清除记录的确认
      ConfirmDialog({
        show: this.confirmClear,
        title: '清除全部专注记录？',
        message: '星光余额、连续天数和本周趋势都会归零，且无法撤销。摆件一旦兑换不会被收回。',
        confirmLabel: '清除',
        danger: true,
        onCancel: (): void => {
          this.confirmClear = false;
        },
        onConfirm: (): void => {
          this.clearRecords().catch((): void => {
          });
        }
      })
    }
    .width('100%')
    .height('100%')
  }
}

/** 打开法务页时带的参数：doc 取 'privacy' 或 'agreement'。 */
export class LegalParams {
  doc: string;

  constructor(doc: string) {
    this.doc = doc;
  }
}
