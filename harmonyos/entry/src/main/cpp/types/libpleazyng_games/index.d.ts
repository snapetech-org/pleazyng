export interface MoonlightAddress { address: string; port: number; directory: string; steam?: boolean }
export interface MoonlightComputer extends MoonlightAddress { host: string }
export interface MoonlightPair extends MoonlightComputer { pin: string }
export interface MoonlightLaunch extends MoonlightComputer {
  game: string; surface: string; controllerOnly?: boolean; compatibility?: boolean;
  width?: number; height?: number; fps?: number; hdr10?: boolean; pyrowave?: boolean;
  bitrate?: number; controllers?: number; audioChannels?: number; codec?: string;
  motion?: boolean; playHostAudio?: boolean;
}
export interface MoonlightHost { id: string; name: string; paired: boolean }
export interface MoonlightGame { id: string; title: string }
export interface MoonlightStreamInfo {
  width: number; height: number; fps: number; codec: string; audioChannels: number;
  presentedFrames: number; droppedFrames: number;
}
export const inspect: (address: MoonlightAddress | MoonlightComputer) => Promise<MoonlightHost>;
export const pair: (computer: MoonlightPair) => Promise<void>;
export const forget: (computer: MoonlightComputer) => Promise<void>;
export const games: (computer: MoonlightComputer) => Promise<MoonlightGame[]>;
export const start: (game: MoonlightLaunch) => Promise<number>;
export const state: (id: number) => number;
export const streamInfo: (id: number) => MoonlightStreamInfo;
export const stop: (id: number) => void;
export const button: (id: number, button: string, down: boolean, deviceId?: number) => void;
export const axis: (id: number, axis: string, value: number, deviceId?: number) => void;
export const disconnectController: (id: number, deviceId: number) => void;
export const controllersAvailable: () => boolean;
export const feedback: (id: number) => number[][];
export const motion: (id: number, deviceId: number, values: number[]) => void;
export const key: (id: number, usage: number, down: boolean) => void;
export const reset: (id: number) => void;
export const pin: () => string;
export const cancelPairing: () => void;
export const microphoneState: (id: number) => number;
export const setMicrophone: (id: number, enabled: boolean) => boolean;
