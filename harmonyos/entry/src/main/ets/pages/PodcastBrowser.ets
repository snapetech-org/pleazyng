import { convertxml } from '@kit.ArkTS';
import { http } from '@kit.NetworkKit';

interface RssNode {
  _name?: string;
  _text?: string;
  _cdata?: string;
  _attributes?: RssAttributes;
  _elements?: RssNode[];
}

interface RssAttributes {
  url?: string;
  type?: string;
}

interface Episode {
  title: string;
  address: string;
}

const maxFeedBytes: number = 2 * 1024 * 1024;

function isHttps(value: string): boolean {
  return value.length <= 1800 && /^https:\/\/[A-Za-z0-9.-]+(?::[0-9]{1,5})?(?:\/[^\s#]*)?$/i.test(value);
}

function episodesFromRss(text: string): Episode[] {
  if (text.length > maxFeedBytes || /<!\s*(DOCTYPE|ENTITY)/i.test(text)) {
    throw new Error('Unsupported feed');
  }
  const document = new convertxml.ConvertXML().convertToJSObject(text) as RssNode;
  const rss = document._elements?.find((node: RssNode): boolean => node._name === 'rss');
  const channel = rss?._elements?.find((node: RssNode): boolean => node._name === 'channel');
  if (!channel) throw new Error('Feed has no RSS channel');
  const result: Episode[] = [];
  const seen = new Set<string>();
  for (const item of channel._elements ?? []) {
    if (item._name !== 'item' || !item._elements) continue;
    const enclosure = item._elements.find((node: RssNode): boolean => {
      const address = node._attributes?.url ?? '';
      return node._name === 'enclosure' && isHttps(address) &&
        (node._attributes?.type ?? '').toLowerCase().startsWith('audio/');
    });
    const address = enclosure?._attributes?.url ?? '';
    if (!address || seen.has(address)) continue;
    const title = item._elements.find((node: RssNode): boolean => node._name === 'title');
    let label = '';
    for (const part of title?._elements ?? []) label += part._text ?? part._cdata ?? '';
    result.push({ title: label.trim().slice(0, 200) || 'Podcast episode', address: address });
    seen.add(address);
    if (result.length >= 100) break;
  }
  return result;
}

@Component
export struct PodcastBrowser {
  onPlay: (address: string, title: string) => void = () => {};
  private active?: http.HttpRequest;
  @State address: string = '';
  @State status: string = '';
  @State loading: boolean = false;
  @State episodes: Episode[] = [];

  aboutToDisappear(): void {
    const request = this.active;
    this.active = undefined;
    request?.destroy();
  }

  private async load(): Promise<void> {
    const link = this.address.trim();
    if (this.loading) return;
    if (!isHttps(link)) {
      this.status = 'Enter the HTTPS address of a public RSS feed.';
      return;
    }
    this.loading = true;
    this.status = '';
    const request = http.createHttp();
    this.active = request;
    try {
      const response = await request.request(link, {
        method: http.RequestMethod.GET,
        header: { 'Accept': 'application/rss+xml, application/xml, text/xml' },
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 10000,
        readTimeout: 15000,
        maxLimit: maxFeedBytes,
        usingCache: false
      });
      if (this.active !== request) return;
      if (response.responseCode !== 200 || typeof response.result !== 'string') throw new Error('Feed unavailable');
      this.episodes = episodesFromRss(response.result);
      if (this.episodes.length === 0) this.status = 'This feed has no supported HTTPS audio episodes.';
    } catch (_) {
      if (this.active === request) this.status = 'This podcast feed could not be opened.';
    } finally {
      if (this.active === request) {
        this.active = undefined;
        this.loading = false;
        request.destroy();
      }
    }
  }

  build() {
    Column({ space: 12 }) {
      Text('Podcast episodes').fontSize(20).fontColor(Color.White).width('100%')
      Row({ space: 8 }) {
        TextInput({ text: this.address, placeholder: 'HTTPS RSS feed address' })
          .layoutWeight(1)
          .onChange((value: string) => this.address = value)
          .onSubmit(() => this.load())
        Button('Open feed').enabled(!this.loading).onClick(() => this.load())
      }.width('100%')
      if (this.loading) {
        LoadingProgress().width(28).height(28)
      }
      if (this.status) {
        Text(this.status).fontColor(Color.White).width('100%')
      }
      ForEach(this.episodes, (episode: Episode) => {
        Button(episode.title).width('100%').onClick(() => this.onPlay(episode.address, episode.title))
      }, (episode: Episode) => episode.address)
    }.width('100%')
  }
}
