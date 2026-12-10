// 웹 검토 의견 창구: GitHub Issues.
// 검토자는 GitHub 이슈 양식으로 의견을 남기고, Claude는 이슈를 읽어 고친 뒤 같은 이슈에 답장을 달아요.
// 이 파일은 의견 남기기 주소를 만들고, 공개 이슈 목록을 읽어 화면에 보여 줘요. 비밀 키는 없어요.
window.FB=(()=>{
  const REPO='tommyhj217/elementary_school';
  const GH='https://github.com/'+REPO;
  const API='https://api.github.com/repos/'+REPO;
  const enc=encodeURIComponent;
  function cardIssueUrl(card,title,kind,text,who){
    const t=`[의견] ${card}${title?' '+title:''} · ${kind}`;
    return `${GH}/issues/new?template=card-review.yml&title=${enc(t)}&card=${enc(card)}&kind=${enc(kind)}&opinion=${enc(text)}${who?'&who='+enc(who):''}`;
  }
  function questionsIssueUrl(ans,who){
    let u=`${GH}/issues/new?template=review-questions.yml&title=${enc('[질문지] 검토 질문지 답변')}`;
    for(const [k,v] of Object.entries(ans)) if(v) u+=`&${k}=${enc(v)}`;
    if(who) u+='&who='+enc(who);
    return u;
  }
  function plainText(card,title,kind,text,who){
    return `[초1 준비 코치 검토 의견]\n카드: ${card}${title?' '+title:''}\n종류: ${kind}\n의견: ${text}${who?'\n남긴 분: '+who:''}`;
  }
  // 이슈 양식 본문("### 제목\n\n값")을 읽어 칸별로 나눠요.
  function parseForm(body){
    const out={}; if(!body) return out;
    const parts=body.split(/^###\s+/m).slice(1);
    for(const p of parts){const i=p.indexOf('\n'); const k=p.slice(0,i).trim(); let v=p.slice(i+1).trim(); if(v==='_No response_') v=''; out[k]=v;}
    return out;
  }
  let cache=null;
  async function loadIssues(){
    if(cache) return cache;
    cache=(async()=>{
      const r=await fetch(`${API}/issues?labels=${enc('검토')}&state=all&per_page=100`,{headers:{Accept:'application/vnd.github+json'}});
      if(!r.ok) throw new Error('issues '+r.status);
      const list=(await r.json()).filter(x=>!x.pull_request);
      return list.map(x=>{const f=parseForm(x.body);
        return {n:x.number,url:x.html_url,title:x.title,state:x.state,labels:x.labels.map(l=>l.name),created:x.created_at,comments:x.comments,commentsUrl:x.comments_url,
          card:(f['카드 번호']||'').trim(),kind:f['어떤 의견인가요?']||'',opinion:f['의견']||'',who:f['어떻게 불러 드릴까요? (선택)']||'',form:f,isQ:x.labels.some(l=>l.name==='질문지')}});
    })();
    return cache;
  }
  async function loadComments(issue){
    if(!issue.comments) return [];
    const r=await fetch(issue.commentsUrl+'?per_page=100',{headers:{Accept:'application/vnd.github+json'}});
    if(!r.ok) return [];
    return (await r.json()).map(c=>({body:c.body,at:c.created_at,user:c.user&&c.user.login,url:c.html_url}));
  }
  return {REPO,GH,cardIssueUrl,questionsIssueUrl,plainText,loadIssues,loadComments,parseForm};
})();
