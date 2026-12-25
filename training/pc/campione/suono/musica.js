// node musica.js durata uscita.f32 look mood seme inizi.json : la musica viene dal motore dell'app (copia fedele in audio.js)
const A=require('/tmp/claude-0/s/504466622366/scratchpad/v3-uno/training/pc/studio/audio.js'),fs=require('fs');const[,,D,out,look,mood,seme,ini]=process.argv;
const p=A.Piano.crea(look,mood,+seme),I=JSON.parse(fs.readFileSync(ini));p.arrangia(I,I.map(()=>null),+D);const m=new A.Musica(p),N=Math.round(D*48000),o=new Float32Array(N*2);
for(let i=0;i<N;i+=4096){const n=Math.min(4096,N-i),l=new Float32Array(n),r=new Float32Array(n);m.next(n,l,r);for(let k=0;k<n;k++){o[(i+k)*2]=l[k];o[(i+k)*2+1]=r[k];}}
fs.writeFileSync(out,Buffer.from(o.buffer));console.log(p.firma);
