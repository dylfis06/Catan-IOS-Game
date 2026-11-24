import {mkdir,copyFile,readdir} from 'node:fs/promises';
const root=new URL('../../Hexfrontier/Assets.xcassets/',import.meta.url);
const destination=new URL('../public/art/',import.meta.url);await mkdir(destination,{recursive:true});
for(const entry of await readdir(root)){if(!entry.startsWith('resource-')&&!entry.startsWith('terrain-'))continue;for(const file of await readdir(new URL(entry+'/',root))){if(file.endsWith('.svg'))await copyFile(new URL(entry+'/'+file,root),new URL(file,destination));}}
