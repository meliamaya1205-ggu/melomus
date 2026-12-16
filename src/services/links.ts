import { Capacitor } from '@capacitor/core'
export const linkOrigin = Capacitor.isNativePlatform()
  ? 'https://melomus.vercel.app' : window.location.origin
