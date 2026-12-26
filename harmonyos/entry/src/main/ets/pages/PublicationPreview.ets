import { common } from '@kit.AbilityKit';
import { fileIo as fs, picker } from '@kit.CoreFileKit';
import { preferences } from '@kit.ArkData';
import { pdfService, pdfViewManager, PdfView } from '@kit.PDFKit';

@Entry
@Component
struct PublicationPreview {
  private controller: pdfViewManager.PdfController = new pdfViewManager.PdfController();
  private storage?: preferences.Preferences;
  private openUri: string = '';
  private stagedPath: string = '';
  private generation: number = 0;
  private alive: boolean = false;
  private loadingDocument: boolean = false;
  private closeAfterLoad: boolean = false;
  @State page: number = 0;
  @State pages: number = 0;
  @State loading: boolean = false;
  @State status: string = '';

  private contextForWindow(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToAppear(): void {
    this.alive = true;
    this.controller.registerPageChangedListener((page: number) => {
      if (!this.alive || this.pages < 1 || page < 0 || page >= this.pages) return;
      this.page = page;
    });
  }

  aboutToDisappear(): void {
    this.alive = false;
    this.generation++;
    // PdfController must not be released while its asynchronous parse is in
    // flight. Defer only that close; picker/copy work is generation-fenced and
    // can still retire an already-open document immediately.
    if (this.loadingDocument) this.closeAfterLoad = true;
    else this.closeDocument();
  }

  private closeDocument(): void {
    if (this.openUri && this.storage) {
      try {
        this.storage.putSync('last-uri', this.openUri);
        this.storage.putSync('last-page', this.page);
        this.storage.flush().catch(() => {});
      } catch (_) {}
    }
    this.openUri = '';
    if (this.stagedPath) {
      try { this.controller.releaseDocument(); } catch (_) {}
      try { fs.unlinkSync(this.stagedPath); } catch (_) {}
      this.stagedPath = '';
    }
    this.pages = 0;
    this.page = 0;
  }

  private async openSelected(): Promise<void> {
    if (this.loading) return;
    this.loading = true;
    this.status = '';
    const request = ++this.generation;
    const context = this.contextForWindow();
    let staging: string = '';
    try {
      const selected = await new picker.DocumentViewPicker(context).select({
        maxSelectNumber: 1,
        fileSuffixFilters: ['PDF|.pdf']
      });
      if (!this.alive || request !== this.generation || selected.length !== 1) return;
      const uri = selected[0];
      const file = fs.openSync(uri, fs.OpenMode.READ_ONLY);
      try {
        const bytes = fs.statSync(file.fd).size;
        if (bytes < 5 || bytes > 128 * 1024 * 1024) {
          this.status = 'Choose a PDF under 128 MB.';
          return;
        }
        staging = context.cacheDir + '/reading-' + Date.now() + '-' + request + '.pdf';
        await fs.copyFile(file.fd, staging);
      } finally {
        fs.closeSync(file);
      }
      if (!this.alive || request !== this.generation) return;
      this.closeDocument();
      this.stagedPath = staging;
      staging = '';
      this.loadingDocument = true;
      let result: pdfService.ParseResult;
      try {
        result = await this.controller.loadDocument(this.stagedPath);
      } finally {
        this.loadingDocument = false;
        if (this.closeAfterLoad) {
          this.closeAfterLoad = false;
          this.closeDocument();
        }
      }
      if (!this.alive || request !== this.generation) {
        return;
      }
      if (result !== pdfService.ParseResult.PARSE_SUCCESS) {
        this.closeDocument();
        this.status = 'This PDF could not be opened. Try an unlocked PDF.';
        return;
      }
      this.pages = this.controller.getPageCount();
      this.openUri = uri;
      try {
        this.storage = await preferences.getPreferences(context, { name: 'publication-reader' });
        if (!this.alive || request !== this.generation) return;
        if (this.storage.getSync('last-uri', '') === uri) {
          const saved = Number(this.storage.getSync('last-page', 0));
          this.goTo(saved);
        }
      } catch (_) { /* The PDF remains readable without resume storage. */ }
    } catch (_) {
      if (this.alive && request === this.generation) {
        if (this.pages === 0 && this.stagedPath) this.closeDocument();
        this.status = 'The selected file could not be read.';
      }
    } finally {
      if (staging) {
        try { fs.unlinkSync(staging); } catch (_) {}
      }
      if (this.alive) this.loading = false;
    }
  }

  private goTo(index: number): void {
    if (!Number.isInteger(index) || index < 0 || index >= this.pages) return;
    this.controller.goToPage(index);
    this.page = index;
  }

  build() {
    Column() {
      Row({ space: 12 }) {
        Button('Back').onClick(() => this.getUIContext().getRouter().back())
        Text('PDF reader').fontSize(20).fontWeight(FontWeight.Medium).layoutWeight(1)
        Button('Choose PDF').enabled(!this.loading).onClick(() => this.openSelected())
      }.width('100%').padding(12)
      if (this.loading) {
        LoadingProgress().width(32).height(32).margin(12)
      }
      if (this.status) { Text(this.status).width('100%').padding(12) }
      PdfView({
        controller: this.controller,
        pageFit: pdfService.PageFit.FIT_WIDTH,
        showScroll: true,
        isContinuous: true
      }).width('100%').layoutWeight(1)
      if (this.pages > 0) {
        Row({ space: 16 }) {
          Button('Previous').enabled(this.page > 0).onClick(() => this.goTo(this.page - 1))
          Text(`Page ${this.page + 1} of ${this.pages}`)
          Button('Next').enabled(this.page + 1 < this.pages).onClick(() => this.goTo(this.page + 1))
        }.width('100%').justifyContent(FlexAlign.Center).padding(12)
      }
    }.width('100%').height('100%')
  }
}
