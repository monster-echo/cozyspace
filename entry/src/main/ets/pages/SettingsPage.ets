import { common, bundleManager } from '@kit.AbilityKit';
import { BusinessError, pasteboard } from '@kit.BasicServicesKit';
import {
  AppTopBar,
  ConfirmDialog,
  ModalOverlay,
  SectionTitle,
  SettingsGroup,
  SettingsRow,
  ThemeManager,
  ThemeMode,
  ToastHost,
  ToastQueue
} from 'core-shell';
import { AppStore } from '../services/AppStore';
import { WebDavSync } from '../services/WebDavSync';
import { BackupBundle } from '../data/BackupCodec';
import { MotionMode } from '../data/Types';
import { formatDateTimeLocal } from '../model/FocusStatsLogic';
import { IconGlyph } from '../components/CozyControls';

const THEMES: ThemeMode[] = ['system', 'light', 'dark'];
const THEME_NAMES: string[] = ['跟随系统', '浅色', '深色'];
const MOTIONS: MotionMode[] = ['system', 'on', 'off'];
const MOTION_NAMES: string[] = ['跟随系统', '开启动效', '省电（静止）'];
const SUPPORT_EMAIL: string = 'hello@zhongbei.tech';

/** P7 设置：Pro 状态卡、外观、数据（本地备份与 WebDAV 同步）、关于。 */
@ComponentV2
export struct SettingsPage {
  @Param store: AppStore = AppStore.getInstance();
  @Local dav: WebDavSync = WebDavSync.getInstance();
  @Local version: string = '';
  @Local confirmClear: boolean = false;
  @Local confirmOverwrite: boolean = false;
  @Local pendingRestore: BackupBundle | null = null;
  @Local restoring: boolean = false;
  @Local davUrl: string = '';
  @Local davUser: string = '';
  @Local davPass: string = '';
  @Local davAutoSync: boolean = false;

  aboutToAppear(): void {
    bundleManager.getBundleInfoForSelf(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT).then((info) => {
      this.version = info.versionName;
    }).catch((_e: BusinessError): void => {
      this.version = '1.1.0';
    });
    this.dav.ensureLoaded(this.store.prefs);
    this.davUrl = this.dav.config.url;
    this.davUser = this.dav.config.username;
    this.davPass = this.dav.config.password;
    this.davAutoSync = this.dav.config.autoSync;
  }

  private hostContext(): common.UIAbilityContext | null {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private topTitle(): string {
    const s: string = this.store.settingsSection;
    if (s === 'appearance') {
      return '外观';
    }
    if (s === 'data') {
      return '数据';
    }
    if (s === 'about') {
      return '关于';
    }
    return '设置';
  }

  private handleBack(): void {
    if (this.store.settingsSection !== '') {
      this.store.settingsSection = '';
      return;
    }
    this.store.pathStack.pop();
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

  private copySupportEmail(): void {
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, SUPPORT_EMAIL);
      pasteboard.getSystemPasteboard().setData(data).then((): void => {
        ToastQueue.show(`已复制邮箱 ${SUPPORT_EMAIL}`);
      }).catch((): void => {
        ToastQueue.show(SUPPORT_EMAIL);
      });
    } catch (_e) {
      ToastQueue.show(SUPPORT_EMAIL);
    }
  }

  private async saveDavConfig(): Promise<void> {
    const trimmedUrl: string = this.davUrl.trim();
    await this.dav.saveConfig(this.store.prefs, {
      enabled: trimmedUrl.length > 0,
      url: trimmedUrl,
      username: this.davUser.trim(),
      password: this.davPass,
      autoSync: this.davAutoSync,
      lastSyncAt: this.dav.config.lastSyncAt,
      lastStatus: this.dav.config.lastStatus
    });
  }

  private async testDav(): Promise<void> {
    await this.saveDavConfig();
    const res = await this.dav.testConnection(this.dav.config);
    ToastQueue.show(res.message);
  }

  private async syncDav(): Promise<void> {
    if (this.dav.syncing) {
      return;
    }
    await this.saveDavConfig();
    const res = await this.dav.syncNow(this.store, false);
    ToastQueue.show(res.message);
  }

  private async exportBackup(): Promise<void> {
    const ctx: common.UIAbilityContext | null = this.hostContext();
    if (!ctx) {
      return;
    }
    try {
      ToastQueue.show(await this.store.exportBackup(ctx));
    } catch (_e) {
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
      } else {
        ToastQueue.show('没有识别到有效的治愈空间备份');
      }
    } catch (_e) {
      // 用户取消选择时无需提示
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
    } catch (_e) {
      ToastQueue.show('恢复没有完成，请再试一次');
    }
    this.restoring = false;
    this.confirmOverwrite = false;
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

  @Builder
  hub() {
    Column({ space: 14 }) {
      this.proCard()
      SettingsGroup() {
        SettingsRow({
          title: '外观',
          subtitle: '主题、动效与专注显示',
          showArrow: true,
          onRowClick: (): void => {
            this.store.settingsSection = 'appearance';
          }
        })
        SettingsRow({
          title: '数据',
          subtitle: '本地备份、WebDAV 云同步与清除记录',
          showArrow: true,
          onRowClick: (): void => {
            this.store.settingsSection = 'data';
          }
        })
        SettingsRow({
          title: '关于',
          subtitle: '协议、联系与版本',
          showArrow: true,
          isLast: true,
          onRowClick: (): void => {
            this.store.settingsSection = 'about';
          }
        })
      }
    }
    .width('100%')
  }

  @Builder
  proCard() {
    if (this.store.isPro) {
      Row({ space: 10 }) {
        IconGlyph({ name: $r('sys.symbol.crown_fill'), glyphSize: 24, color: $r('app.color.pro_border') })
        Column({ space: 3 }) {
          Text('已解锁 Pro').fontSize(16).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink_primary'))
          Text('全部场景、声音与摆件都已打开').fontSize(12).fontColor($r('app.color.ink_secondary'))
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .padding(16)
      .borderRadius(20)
      .backgroundColor($r('app.color.bg_card'))
      .border({ width: 1, color: $r('app.color.pro_border') })
    } else {
      Row({ space: 10 }) {
        IconGlyph({ name: $r('sys.symbol.crown'), glyphSize: 26, color: $r('app.color.pro_border') })
        Column({ space: 3 }) {
          Text('解锁 Pro').fontSize(16).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink_primary'))
          Text('全部场景、昼夜晴雨、全套声音与摆件').fontSize(12).fontColor($r('app.color.ink_secondary'))
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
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
      .border({ width: 1, color: $r('app.color.pro_border') })
      .accessibilityText('查看 Pro')
      .onClick((): void => this.store.openPage('pro'))
    }
  }

  @Builder
  webDavCard() {
    Column({ space: 10 }) {
      TextInput({
        text: this.davUrl,
        placeholder: 'WebDAV 地址（如 https://dav.jianguoyun.com/dav/cozy/）'
      })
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
          this.davUrl = v;
        })

      TextInput({
        text: this.davUser,
        placeholder: '用户名 / 邮箱'
      })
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
          this.davUser = v;
        })

      TextInput({
        text: this.davPass,
        placeholder: '应用专用密码 / Token'
      })
        .type(InputType.Password)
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
          this.davPass = v;
        })

      Row({ space: 10 }) {
        Column({ space: 2 }) {
          Text('启动时自动同步')
            .fontSize(15)
            .fontColor($r('app.color.ink_primary'))
          Text('按主键合并专注记录、待办、混音配方与摆件')
            .fontSize(12)
            .fontColor($r('app.color.ink_secondary'))
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Toggle({ type: ToggleType.Switch, isOn: this.davAutoSync })
          .selectedColor($r('app.color.accent_strong'))
          .onChange((on: boolean): void => {
            this.davAutoSync = on;
            this.saveDavConfig().catch((): void => {});
          })
      }
      .width('100%')
      .constraintSize({ minHeight: 48 })

      Row({ space: 10 }) {
        Button('测试连接')
          .layoutWeight(1)
          .height(44)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ink_primary'))
          .backgroundColor($r('app.color.bg_primary'))
          .border({ width: 1, color: $r('app.color.field_border') })
          .borderRadius(12)
          .enabled(!this.dav.syncing)
          .onClick((): void => {
            this.testDav().catch((): void => {});
          })
        Button(this.dav.syncing ? '同步中…' : '立即同步')
          .layoutWeight(1)
          .height(44)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
          .backgroundColor($r('app.color.accent_strong'))
          .borderRadius(12)
          .enabled(!this.dav.syncing)
          .onClick((): void => {
            this.syncDav().catch((): void => {});
          })
      }
      .width('100%')

      if (this.dav.config.lastStatus.length > 0) {
        Text(`${this.dav.config.lastStatus}${this.dav.config.lastSyncAt > 0 ? ' · ' + formatDateTimeLocal(this.dav.config.lastSyncAt) : ''}`)
          .fontSize(12)
          .fontColor($r('app.color.ink_secondary'))
          .width('100%')
      }
    }
    .width('100%')
    .padding(16)
    .borderRadius(20)
    .backgroundColor($r('app.color.bg_card'))
  }

  @Builder
  sectionView() {
    Column({ space: 14 }) {
      if (this.store.settingsSection === 'appearance') {
        SectionTitle({ text: '显示与反馈', inset: 0 })
        SettingsGroup() {
          SettingsRow({
            title: '外观主题',
            subtitle: '二级页面的深浅色模式',
            valueText: THEME_NAMES[THEMES.indexOf(this.store.themeMode)],
            showArrow: true,
            onRowClick: (): void => this.cycleTheme()
          })
          SettingsRow({
            title: '减弱动态效果',
            subtitle: '省电模式下场景与小橘微动效静止',
            valueText: MOTION_NAMES[MOTIONS.indexOf(this.store.motionMode)],
            onRowClick: (): void => this.cycleMotion()
          })
          SettingsRow({
            title: '专注时屏幕常亮',
            showToggle: true,
            toggleOn: this.store.keepScreenOn,
            onToggle: (on: boolean): void => this.store.setKeepScreenOn(on)
          })
          SettingsRow({
            title: '完成柔和提示音',
            showToggle: true,
            toggleOn: this.store.chimeOn,
            isLast: true,
            onToggle: (on: boolean): void => this.store.setChimeOn(on)
          })
        }
      } else if (this.store.settingsSection === 'data') {
        SectionTitle({ text: '本机备份', inset: 0 })
        SettingsGroup() {
          SettingsRow({
            title: '备份导出',
            subtitle: '记录、待办、混音与偏好存成 JSON',
            showArrow: true,
            onRowClick: (): void => {
              this.exportBackup().catch((): void => {});
            }
          })
          SettingsRow({
            title: '从备份恢复',
            subtitle: '选择备份，预览后合并或覆盖',
            showArrow: true,
            onRowClick: (): void => {
              this.pickBackup().catch((): void => {});
            }
          })
          SettingsRow({
            title: '清除全部专注记录',
            subtitle: '只删记录，场景与已兑换摆件不变',
            danger: true,
            isLast: true,
            onRowClick: (): void => {
              this.confirmClear = true;
            }
          })
        }

        SectionTitle({ text: 'WebDAV 云同步（可选）', inset: 0 })
        this.webDavCard()
      } else {
        SectionTitle({ text: '关于与协议', inset: 0 })
        SettingsGroup() {
          SettingsRow({
            title: '联系我们',
            subtitle: `${SUPPORT_EMAIL}（点按复制）`,
            showArrow: false,
            onRowClick: (): void => this.copySupportEmail()
          })
          SettingsRow({
            title: '隐私政策',
            showArrow: true,
            onRowClick: (): void => this.store.openPage('legal', this.legalParam('privacy'))
          })
          SettingsRow({
            title: '用户协议',
            showArrow: true,
            onRowClick: (): void => this.store.openPage('legal', this.legalParam('agreement'))
          })
          SettingsRow({ title: '版本', valueText: this.version, isLast: true })
        }
      }
      Blank().height(20)
    }
    .width('100%')
  }

  build() {
    Stack() {
      Column() {
        AppTopBar({
          title: this.topTitle(),
          onBack: (): void => this.handleBack()
        })
        Scroll() {
          Column({ space: 14 }) {
            if (this.store.settingsSection === '') {
              this.hub()
            } else {
              this.sectionView()
            }
          }
          .width('100%')
          .constraintSize({ maxWidth: 720 })
          .padding({ left: 16, right: 16, top: 4, bottom: 16 })
        }
        .layoutWeight(1)
        .width('100%')
        .align(Alignment.Top)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
      .width('100%')
      .height('100%')
      .padding({ top: this.store.topInsetVp, bottom: this.store.bottomInsetVp })
      .backgroundColor($r('app.color.bg_primary'))

      // 恢复预览弹窗：覆盖按钮使用 danger_solid 并要求二次确认
      ModalOverlay({
        show: this.pendingRestore !== null && !this.confirmOverwrite,
        onClose: (): void => {
          this.pendingRestore = null;
        }
      }) {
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
          Text('合并：按主键安全合并记录与待办，现有设置不变。\n覆盖：清空本地数据后整份还原。')
            .fontSize(13)
            .lineHeight(20)
            .fontColor($r('app.color.ink_secondary'))
            .width('100%')
          Row({ space: 12 }) {
            Button(this.restoring ? '处理中…' : '覆盖')
              .layoutWeight(1)
              .height(44)
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .backgroundColor($r('app.color.danger_solid'))
              .borderRadius(14)
              .enabled(!this.restoring)
              .onClick((): void => {
                this.confirmOverwrite = true;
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
                this.restore(true).catch((): void => {});
              })
          }
          .width('100%')
        }
        .width('100%')
      }

      // 覆盖恢复的二次确认
      ConfirmDialog({
        show: this.confirmOverwrite,
        title: '确认覆盖本地数据？',
        message: '本机现有的专注记录、待办、混音预设和设置将被备份文件替换，此操作无法撤销。',
        confirmLabel: '确认覆盖',
        danger: true,
        onCancel: (): void => {
          this.confirmOverwrite = false;
        },
        onConfirm: (): void => {
          this.restore(false).catch((): void => {});
        }
      })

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
          this.clearRecords().catch((): void => {});
        }
      })

      ToastHost()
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
