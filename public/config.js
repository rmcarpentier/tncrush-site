window.TN={url:"https://rmxanrzcusheoaphljyg.supabase.co",key:"sb_publishable_oxR51m3cKAvpbn4sym-14w_1aU9xlPT"};
window.tnGet=async p=>{const r=await fetch(TN.url+"/rest/v1/"+p,{headers:{apikey:TN.key}});if(!r.ok)throw new Error(r.status);return r.json()};
window.tnEsc=s=>String(s==null?"":s).replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
window.tnDate=d=>{if(!d)return"";const[y,m,dd]=d.split("-");return new Date(+y,m-1,+dd).toLocaleDateString("en-US",{month:"short",day:"numeric",year:"numeric"})};
window.tnClock=t=>{if(!t)return"";const[h,m]=t.split(":");const H=+h;return(H%12||12)+":"+m+" "+(H<12?"AM":"PM")};
window.tnWhen=x=>x.mode==="private"?"Private tryouts (by invitation)":x.mode==="tbd"?"Date to be announced":tnDate(x.date)+(x.time?" at "+tnClock(x.time):"");
window.tnWhere=x=>[[x.loc,x.field].filter(Boolean).join(", "),[x.city,x.state].filter(Boolean).join(", ")].filter(Boolean).join(" · ")||"Location to be announced";
