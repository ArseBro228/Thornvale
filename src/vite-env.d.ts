/// <reference types="svelte" />
/// <reference types="vite/client" />
declare const __APP_VERSION__: string;
// v0.40.1: made from src/lib/patchnotes.ts by the build (scripts/lib/patchnotes.mjs).
declare module 'virtual:patchnotes' {
  export const PATCH_NOTES: import('./lib/patchnotes').PatchNote[];
  export const OLDER: string[];
}
declare module 'virtual:patchnotes-older' {
  export const OLDER_NOTES: import('./lib/patchnotes').PatchNote[];
}
// v0.42.4: name -> address of every picture in src/assets/art and src/assets/stage (scripts/lib/pictures.mjs).
declare module 'virtual:pictures/*' {
  const urls: Record<string, string>;
  export default urls;
}
