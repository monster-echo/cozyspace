import { pasteboard } from '@kit.BasicServicesKit';
import { AmbientDef, AmbientMix, LofiDef, SoundCatalog } from 'core-audio';
import { MixPreset } from '../data/Types';
import { AppStore, SheetKind } from '../services/AppStore';
import { SceneCatalog } from '../scenes/SceneCatalog';
import { isMixMatchingPreset } from '../model/FocusStatsLogic';
import { ToastQueue, SectionTitle, ChoiceChip } from 'core-shell';
import { formatDuration } from '../common/Format';
import { IconGlyph } from '../components/CozyControls';
import { LengthMetrics } from '@kit.ArkUI';

const CATEGORIES: string[][] = [['nature', '自然'], ['indoor', '室内'], ['noise', '纯噪音'], ['life', '生活']];

/** 一行音量：名称 + 滑杆 + 百分比。拖动时实时改混音。 */
@ComponentV2
export struct VolumeRow {
  @Param name: string = '';
  @Param gain: number = 0;
  @Param a11y: string = '';
  @Event onChange: (gain: number) => void = () => {};

  build() {
    Row({ space: 10 }) {
      Text(this.name)
        .fontSize(14)
        .fontColor($r('app.color.ink_primary'))
        .width(88)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Slider({ value: Math.round(this.gain * 100), min: 0, max: 100, step: 1, style: SliderStyle.OutSet })
        .layoutWeight(1)
        .selectedColor($r('app.color.accent_strong'))
        .trackColor($r('app.color.field_border'))
        .accessibilityText(this.a11y.length > 0 ? this.a11y : `${this.name}的音量`)
        .onChange((value: number): void => {
          this.onChange(value / 100);
        })
      Text(`${Math.round(this.gain * 100)}%`)
        .fontSize(13)
        .fontColor($r('app.color.ink_secondary'))
        .width(38)
        .textAlign(TextAlign.End)
        .fontFeature('tnum')
    }
    .width('100%')
    .constraintSize({ minHeight: 44 })
  }
}

/** P3 声音混音台：空间配方（混音+可选场景绑定）、预设重命名与删除确认、Lofi 电台、环境音、各轨音量。 */
@ComponentV2
export struct MixerSheet {
  @Param store: AppStore = AppStore.getInstance();
  @Local showSave: boolean = false;
  @Local showImportCode: boolean = false;
  @Local importCodeDraft: string = '';
  @Local presetName: string = '';
  @Local bindScene: boolean = true;
  @Local renamingId: string = '';
  @Local renameDraft: string = '';

  private nameOfAmbient(id: string): string {
    const def: AmbientDef | null = SoundCatalog.findAmbient(id);
    return def ? def.name : id;
  }

  private statusText(): string {
    if (!this.store.hasSound) {
      return '还没有挑声音';
    }
    const names: string[] = [];
    if (this.store.lofiId.length > 0) {
      const lofi: LofiDef | null = SoundCatalog.findLofi(this.store.lofiId);
      if (lofi) {
        names.push(lofi.name);
      }
    }
    for (let i = 0; i < this.store.ambient.length && names.length < 3; i++) {
      names.push(this.nameOfAmbient(this.store.ambient[i].id));
    }
    return names.join(' + ');
  }

  /** 当前混音（含音量与绑定的场景/时段）是否严格等于某个预设。 */
  private isPresetActive(preset: MixPreset): boolean {
    return isMixMatchingPreset(
      {
        lofiId: this.store.lofiId,
        lofiGain: this.store.lofiGain,
        ambient: this.store.ambient,
        sceneId: this.store.sceneId,
        phase: this.store.phase,
        weather: this.store.weather
      },
      {
        lofiId: preset.lofiId,
        lofiGain: preset.lofiGain,
        ambient: preset.ambient,
        sceneId: preset.sceneId ?? '',
        phase: preset.phase ?? '',
        weather: preset.weather ?? ''
      },
      this.store.isPro
    );
  }

  private applyPreset(preset: MixPreset): void {
    const message: string | null = this.store.applyPreset(preset);
    if (message) {
      ToastQueue.show(message);
    }
  }

  private save(): void {
    const message: string | null = this.store.savePreset(this.presetName, this.bindScene);
    if (message) {
      ToastQueue.show(message);
    } else {
      this.showSave = false;
      this.presetName = '';
      ToastQueue.show(this.bindScene ? '已保存空间配方（混音与场景）' : '已保存当前混音');
    }
  }

  private copyRecipeCode(): void {
    const code: string | null = this.store.encodeCurrentRecipe(this.presetName);
    if (!code) {
      ToastQueue.show('先挑至少一轨声音再生成配方口令');
      return;
    }
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, code);
      pasteboard.getSystemPasteboard().setData(data).then((): void => {
        ToastQueue.show('已复制空间配方口令，发给好友即可导入');
      }).catch((): void => {
        ToastQueue.show(code);
      });
    } catch (_e) {
      ToastQueue.show(code);
    }
  }

  private submitImportCode(): void {
    const trimmed: string = this.importCodeDraft.trim();
    if (trimmed.length === 0) {
      ToastQueue.show('请粘贴 CSPC1: 开头的空间配方口令');
      return;
    }
    const res = this.store.importSpaceRecipe(trimmed);
    ToastQueue.show(res.message);
    if (res.ok) {
      this.importCodeDraft = '';
      this.showImportCode = false;
    }
  }

  private startRename(preset: MixPreset): void {
    this.showSave = false;
    this.renamingId = preset.id;
    this.renameDraft = preset.name;
  }

  private commitRename(): void {
    const err: string | null = this.store.renamePreset(this.renamingId, this.renameDraft);
    if (err) {
      ToastQueue.show(err);
      return;
    }
    this.renamingId = '';
    this.renameDraft = '';
    ToastQueue.show('已重命名预设');
  }

  private presetDisplayLabel(preset: MixPreset): string {
    if (preset.sceneId && preset.sceneId.length > 0) {
      return `${preset.name} · ${SceneCatalog.find(preset.sceneId).name}`;
    }
    return preset.name;
  }

  private soundsOf(category: string): AmbientDef[] {
    const out: AmbientDef[] = [];
    for (let i = 0; i < SoundCatalog.ambient.length; i++) {
      if (SoundCatalog.ambient[i].category === category) {
        out.push(SoundCatalog.ambient[i]);
      }
    }
    return out;
  }

  /** 自定义预设胶囊：支持一键套用、重命名与带确认删除。 */
  @Builder
  customPresetChip(preset: MixPreset) {
    Row({ space: 2 }) {
      Text(this.presetDisplayLabel(preset))
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.isPresetActive(preset) ? Color.White : $r('app.color.ink_primary'))
        .maxLines(1)
        .padding({ left: 14, right: 4 })
        .height(44)
        .onClick((): void => this.applyPreset(preset))
      Button({ type: ButtonType.Circle }) {
        Image($r('app.media.ic_shell_edit'))
          .width(14)
          .height(14)
          .fillColor(this.isPresetActive(preset) ? Color.White : $r('app.color.ink_secondary'))
      }
      .width(36)
      .height(36)
      .backgroundColor(Color.Transparent)
      .accessibilityText(`重命名预设 ${preset.name}`)
      .onClick((): void => this.startRename(preset))
      Button({ type: ButtonType.Circle }) {
        Image($r('app.media.ic_shell_close'))
          .width(14)
          .height(14)
          .fillColor(this.isPresetActive(preset) ? Color.White : $r('app.color.ink_secondary'))
      }
      .width(36)
      .height(36)
      .backgroundColor(Color.Transparent)
      .accessibilityText(`删除预设 ${preset.name}`)
      .onClick((): void => this.store.requestDeletePreset(preset))
    }
    .height(44)
    .padding({ right: 4 })
    .borderRadius(22)
    .backgroundColor(this.isPresetActive(preset) ? $r('app.color.accent_strong') : $r('app.color.bg_card'))
    .border({
      width: 1,
      color: this.isPresetActive(preset) ? $r('app.color.accent_strong') : $r('app.color.field_border')
    })
  }

  build() {
    Column({ space: 10 }) {
      // 总开关
      Row({ space: 14 }) {
        Button({ type: ButtonType.Circle }) {
          IconGlyph({
            name: this.store.engine.isPlaying ? $r('sys.symbol.pause_fill') : $r('sys.symbol.play_fill'),
            glyphSize: 26,
            color: '#F5F2FB'
          })
        }
        .width(54)
        .height(54)
        .backgroundColor($r('app.color.accent_strong'))
        .accessibilityText(this.store.engine.isPlaying ? '暂停全部声音' : '播放当前混音')
        .onClick((): void => this.store.togglePlayback())

        Column({ space: 3 }) {
          Text(this.store.engine.isPlaying ? '正在播放' : (this.store.hasSound ? '已就绪' : '还没挑声音'))
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.ink_primary'))
          Text(this.statusText())
            .fontSize(12)
            .fontColor($r('app.color.ink_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Column({ space: 2 }) {
          Text(formatDuration(this.store.todaySeconds))
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.accent_text'))
          Text('今日专注')
            .fontSize(12)
            .fontColor($r('app.color.ink_secondary'))
        }
        .alignItems(HorizontalAlign.End)
      }
      .width('100%')
      .padding({ left: 16, right: 16 })

      // 预设条
      Scroll() {
        Row({ space: 8 }) {
          ForEach(this.store.presets, (preset: MixPreset) => {
            if (preset.builtIn) {
              ChoiceChip({
                label: preset.name,
                selected: this.isPresetActive(preset),
                onSelect: (): void => this.applyPreset(preset)
              })
            } else {
              this.customPresetChip(preset)
            }
          }, (preset: MixPreset): string => `${preset.id}_${preset.name}_${preset.sceneId ?? ''}`)
          ChoiceChip({
            label: '＋ 保存当前',
            selected: this.showSave,
            onSelect: (): void => {
              if (!this.store.canSavePreset) {
                ToastQueue.show('免费版最多保存 2 个混音预设，Pro 不限');
                this.store.openSheet(SheetKind.PRO);
                return;
              }
              this.renamingId = '';
              this.showImportCode = false;
              this.presetName = '';
              this.showSave = !this.showSave;
            }
          })
        }
        .padding({ left: 16, right: 16 })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')

      // 空间配方口令分享与导入
      Row({ space: 10 }) {
        Button('复制配方口令')
          .layoutWeight(1)
          .height(44)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ink_primary'))
          .backgroundColor($r('app.color.bg_card'))
          .border({ width: 1, color: $r('app.color.field_border') })
          .borderRadius(14)
          .onClick((): void => this.copyRecipeCode())
        Button(this.showImportCode ? '收起口令导入' : '口令导入配方')
          .layoutWeight(1)
          .height(44)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.showImportCode ? Color.White : $r('app.color.ink_primary'))
          .backgroundColor(this.showImportCode ? $r('app.color.accent_strong') : $r('app.color.bg_card'))
          .border({
            width: 1,
            color: this.showImportCode ? $r('app.color.accent_strong') : $r('app.color.field_border')
          })
          .borderRadius(14)
          .onClick((): void => {
            this.showSave = false;
            this.renamingId = '';
            this.showImportCode = !this.showImportCode;
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })

      if (this.showImportCode) {
        Column({ space: 8 }) {
          Row({ space: 8 }) {
            TextInput({ text: this.importCodeDraft, placeholder: '粘贴 CSPC1:... 空间配方口令' })
              .layoutWeight(1)
              .height(44)
              .fontSize(14)
              .fontColor($r('app.color.ink_primary'))
              .placeholderColor($r('app.color.ink_secondary'))
              .caretColor($r('app.color.accent_text'))
              .borderRadius(14)
              .backgroundColor($r('app.color.bg_primary'))
              .border({ width: 1, color: $r('app.color.field_border') })
              .enterKeyType(EnterKeyType.Done)
              .onChange((v: string): void => {
                this.importCodeDraft = v;
              })
              .onSubmit((): void => this.submitImportCode())
            Button('导入')
              .height(44)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .backgroundColor($r('app.color.accent_strong'))
              .borderRadius(14)
              .onClick((): void => this.submitImportCode())
          }
          .width('100%')
          Text('支持混音轨道、Lofi 电台与场景晴雨昼夜一键还原')
            .fontSize(12)
            .fontColor($r('app.color.ink_secondary'))
            .width('100%')
        }
        .width('100%')
        .padding(14)
        .margin({ left: 16, right: 16 })
        .constraintSize({ maxWidth: 'calc(100% - 32vp)' })
        .borderRadius(16)
        .backgroundColor($r('app.color.bg_card'))
        .border({ width: 1, color: $r('app.color.line') })
      }

      if (this.showSave) {
        Column({ space: 10 }) {
          Row({ space: 8 }) {
            TextInput({ text: this.presetName, placeholder: '给这套空间配方起个名字' })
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
              .onChange((value: string): void => {
                this.presetName = value;
              })
              .onSubmit((): void => this.save())
            Button('保存')
              .height(44)
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .backgroundColor($r('app.color.accent_strong'))
              .borderRadius(14)
              .onClick((): void => this.save())
          }
          .width('100%')

          Row({ space: 10 }) {
            Column({ space: 2 }) {
              Text('同时记住当前场景与时段')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.ink_primary'))
              Text(`${this.store.sceneDef().name} · ${SceneCatalog.phaseName(this.store.phase)} · ${SceneCatalog.weatherName(this.store.weather)}`)
                .fontSize(12)
                .fontColor($r('app.color.ink_secondary'))
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            Toggle({ type: ToggleType.Switch, isOn: this.bindScene })
              .selectedColor($r('app.color.accent_strong'))
              .onChange((on: boolean): void => {
                this.bindScene = on;
              })
          }
          .width('100%')
          .constraintSize({ minHeight: 44 })
        }
        .width('100%')
        .padding(14)
        .margin({ left: 16, right: 16 })
        .constraintSize({ maxWidth: 'calc(100% - 32vp)' })
        .borderRadius(16)
        .backgroundColor($r('app.color.bg_card'))
        .border({ width: 1, color: $r('app.color.line') })
      }

      if (this.renamingId.length > 0) {
        Row({ space: 8 }) {
          TextInput({ text: this.renameDraft, placeholder: '输入新的预设名称' })
            .layoutWeight(1)
            .height(44)
            .fontSize(15)
            .fontColor($r('app.color.ink_primary'))
            .placeholderColor($r('app.color.ink_secondary'))
            .caretColor($r('app.color.accent_text'))
            .borderRadius(14)
            .backgroundColor($r('app.color.bg_card'))
            .border({ width: 1, color: $r('app.color.field_border') })
            .enterKeyType(EnterKeyType.Done)
            .onChange((v: string): void => {
              this.renameDraft = v;
            })
            .onSubmit((): void => this.commitRename())
          Button('保存')
            .height(44)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
            .backgroundColor($r('app.color.accent_strong'))
            .borderRadius(14)
            .onClick((): void => this.commitRename())
          Button('取消')
            .height(44)
            .fontSize(14)
            .fontColor($r('app.color.ink_primary'))
            .backgroundColor($r('app.color.bg_card'))
            .border({ width: 1, color: $r('app.color.field_border') })
            .borderRadius(14)
            .onClick((): void => {
              this.renamingId = '';
              this.renameDraft = '';
            })
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
      }

      // Lofi 电台
      SectionTitle({ text: 'Lofi 电台 · 单选', inset: 16 })
      if (this.store.lofiId.length > 0) {
        Column() {
          VolumeRow({
            name: '电台音量',
            gain: this.store.lofiGain,
            a11y: 'Lofi 电台音量',
            onChange: (gain: number): void => this.store.setLofi(this.store.lofiId, gain)
          })
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
      }
      Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
        ForEach(SoundCatalog.lofi, (lofi: LofiDef) => {
          ChoiceChip({
            label: lofi.name,
            selected: this.store.lofiId === lofi.id || this.store.previewing === lofi.id,
            isPro: lofi.isPro,
            onSelect: (): void => this.store.toggleLofi(lofi.id)
          })
        }, (lofi: LofiDef): string => lofi.id)
      }
      .width('100%')
      .padding({ left: 16, right: 16 })

      // 环境音
      SectionTitle({ text: `环境白噪音 · 已选 ${this.store.ambient.length}/${this.store.maxAmbientTracks} 轨`, inset: 16 })
      ForEach(CATEGORIES, (group: string[]) => {
        Column({ space: 2 }) {
          Text(group[1])
            .fontSize(12)
            .fontColor($r('app.color.ink_secondary'))
            .padding({ left: 2, top: 4 })
          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
            ForEach(this.soundsOf(group[0]), (sound: AmbientDef) => {
              ChoiceChip({
                label: sound.name,
                selected: this.store.ambientGain(sound.id) > 0 || this.store.previewing === sound.id,
                isPro: sound.isPro,
                onSelect: (): void => this.store.toggleAmbient(sound.id)
              })
            }, (sound: AmbientDef): string => sound.id)
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
        .alignItems(HorizontalAlign.Start)
      }, (group: string[]): string => group[0])

      if (this.store.ambient.length > 0) {
        SectionTitle({ text: '各轨音量', inset: 16 })
        Column({ space: 2 }) {
          ForEach(this.store.ambient, (track: AmbientMix) => {
            VolumeRow({
              name: this.nameOfAmbient(track.id),
              gain: track.gain,
              onChange: (gain: number): void => {
                this.store.setAmbient(track.id, gain);
              }
            })
          }, (track: AmbientMix): string => track.id)
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
      }

      if (this.store.previewing.length > 0) {
        Row({ space: 10 }) {
          Text('试听中 · 15 秒后恢复原来的混音')
            .fontSize(13)
            .fontColor($r('app.color.ink_secondary'))
            .layoutWeight(1)
          Button('解锁 Pro')
            .height(44)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
            .backgroundColor($r('app.color.pro_gold'))
            .borderRadius(22)
            .onClick((): void => this.store.openSheet(SheetKind.PRO))
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
        .margin({ top: 6 })
      }
      Blank().height(16)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
