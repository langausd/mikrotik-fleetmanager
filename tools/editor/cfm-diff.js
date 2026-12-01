  // Zeilen-Diff (TODO 102, DT3.1.3): zwei Fassungen einer Datei als Text im Stil von diff -u mit k Zeilen Kontext,
  // "" bei gleichem Inhalt. Gleicher Anfang und gleiches Ende werden vorab abgeschnitten, der Rest per längster
  // gemeinsamer Teilfolge verglichen; über 4 Mio. Zellen (sehr große, ganz verschiedene Dateien) als ein Block.
  // Knapp geschrieben: jedes Leerzeichen kostet im Lesezeichen drei Zeichen (build.py, Grenze 60 000).
  const lineDiff=(a,b,k=2)=>{
    const sp=(t)=>String(t).replace(/\r/g,'').split('\n'),A=sp(a),B=sp(b);
    let p=0,q=0;
    while(p<A.length&&p<B.length&&A[p]===B[p])p++;
    while(q<A.length-p&&q<B.length-p&&A[A.length-1-q]===B[B.length-1-q])q++;
    const x=A.slice(p,A.length-q),y=B.slice(p,B.length-q),n=x.length,m=y.length;
    if(!n&&!m)return'';
    let o=[];
    if(n*m>4e6)o=x.map((l)=>'-'+l).concat(y.map((l)=>'+'+l));
    else{
      const L=Array.from({length:n+1},()=>new Uint32Array(m+1));
      for(let i=n-1;i>=0;i--)for(let j=m-1;j>=0;j--)L[i][j]=x[i]===y[j]?L[i+1][j+1]+1:Math.max(L[i+1][j],L[i][j+1]);
      for(let i=0,j=0;i<n||j<m;){
        if(i<n&&j<m&&x[i]===y[j]){o.push(' '+x[i]);i++;j++;}
        else if(i<n&&(j>=m||L[i+1][j]>=L[i][j+1]))o.push('-'+x[i++]);
        else o.push('+'+y[j++]);
      }
    }
    const al=A.slice(0,p).map((l)=>' '+l).concat(o,A.slice(A.length-q).map((l)=>' '+l)),sh=al.map(()=>0),r=[];
    al.forEach((l,i)=>{if(l[0]!==' ')for(let j=Math.max(0,i-k);j<=Math.min(al.length-1,i+k);j++)sh[j]=1;});
    for(let i=0,la=1,lb=1;i<al.length;){
      if(!sh[i]){la++;lb++;i++;continue;}
      let e=i,na=0,nb=0;
      while(e<al.length&&sh[e])e++;
      for(let j=i;j<e;j++){if(al[j][0]!=='+')na++;if(al[j][0]!=='-')nb++;}
      r.push('@@ -'+la+','+na+' +'+lb+','+nb+' @@',...al.slice(i,e));
      la+=na;lb+=nb;i=e;
    }
    return r.join('\n');
  };
