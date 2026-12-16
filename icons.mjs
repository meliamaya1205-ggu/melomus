import sharp from 'sharp'
const icon=(size,path,pad=0)=>sharp('public/logo.png').resize(size-pad*2,size-pad*2).flatten({background:'#faf8f5'}).extend({top:pad,bottom:pad,left:pad,right:pad,background:'#faf8f5'}).png().toFile(path)
for(const size of [192,512])await icon(size,'public/icon-'+size+'.png')
await icon(180,'public/apple-touch-icon.png')
await icon(1024,'ios/App/App/Assets.xcassets/AppIcon.appiconset/AppIcon-512@2x.png')
for(const [density,scale] of Object.entries({mdpi:1,hdpi:1.5,xhdpi:2,xxhdpi:3,xxxhdpi:4})){
 const prefix='android/app/src/main/res/mipmap-'+density+'/ic_launcher'
 await icon(48*scale,prefix+'.png')
 await icon(48*scale,prefix+'_round.png')
 await icon(108*scale,prefix+'_foreground.png',24*scale)
}