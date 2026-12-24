# The reading page for round 3, made from round 1's (index.html):
#   lua5.1 tools/talk.lua page round3 > out/round3.json ; python tools/reading-page/make3.py out/index.html
import sys, json, re, os
here = os.path.dirname(os.path.abspath(__file__))
s = open(os.path.join(here, "index.html"), encoding="utf-8").read()
def r(a, b):
    global s
    assert s.count(a) == 1, (s.count(a), a[:80])
    s = s.replace(a, b)
s = s.replace("60 conversations", "147 conversations with the people you travel and live with,")
s = s.replace("Survivor talk, round 1", "Survivor talk, round 3").replace("round1.json", "round3.json").replace("hnMarks", "hnMarks3").replace("hnFam", "hnFam3")
r("Meet a stranger and talk. Below, tap any line that sounds wrong.", "Talk to somebody you travel or live with. Below, tap any line that sounds wrong.")
r(re.search(r"const FAMS=\{.*?\};", s).group(0), 'const FAMS={together:"Together",home:"Home",before:"Before",feelings:"Feelings",people:"Other people"};')
r('fam="meeting",marks', 'fam="together",marks')
r('fam="meeting";', 'fam="together";')
F = {
 "together": "they travel with you", "waiting": "you asked them to wait", "with.others": "others travel with you", "housemate": "they live with you", "here.fits": "this house would do",
 "would.come": "they'd come along", "would.stay": "they'd live with you", "for.love": "they came because they like you", "for.fear": "they came out of fear", "live.love": "they live here because they like you", "live.fear": "they live here out of fear", "they.grudge": "they hold something against you", "you.bleeding": "you're bleeding",
 "together.long": "you've travelled together for over a week", "together.new": "you've just started travelling together", "leads.you": "you follow them", "you.fled": "you ran and left them", "just.fought": "there was just a fight", "you.hurt.them": "you hurt them once", "they.saved.you": "they saved your life", "you.saved.them": "you saved their life", "away.long": "you haven't met for over a week",
 "home.new": "you've just moved in together", "home.long": "you've lived together for weeks", "home.many": "three or more live here", "home.yours": "it was your house first", "home.foodlow": "food is low", "home.foodfull": "there's plenty of food", "home.waterlow": "water is low", "home.unsafe": "the house isn't safe", "they.brought": "they brought something in today",
 "they.open": "they trust you with their past", "they.close": "they trust you with nearly anything", "they.honest": "they're honest",
 "was.builder": "they built or fixed things", "was.care": "they were a nurse or doctor", "was.law": "they were police or a guard", "was.army": "they were a soldier", "was.fire": "they were a firefighter", "was.land": "they worked the land", "was.kitchen": "they were a cook", "was.thief": "they were a burglar", "was.nothing": "they had no job", "was.other": "they did something else",
 "lost.partner": "they lost a partner", "lost.parent": "they lost a parent", "lost.sibling": "they lost a brother or sister", "lost.friend": "they lost a friend", "lost.nobody": "they had nobody to lose",
 "got.woods": "they lived in the woods at first", "got.hid": "they hid at first", "got.people": "they were in a group at first", "got.alone": "they were on their own at first", "got.fought": "they fought their way out",
 "secret.left": "their secret: they left somebody behind", "secret.killed": "their secret: they killed a living person", "secret.stole": "their secret: they stole from people in need", "secret.lied": "their secret: they aren't who they say",
 "shaken": "they're shaken", "shaken.badly": "they're badly shaken", "killed.today": "they put down the dead today", "killed.person": "they've killed a living person", "saw.death": "they saw somebody die", "grief.fresh": "somebody they cared for died days ago", "grief.old": "somebody they cared for died weeks ago", "feels.low": "they feel low", "feels.good": "they feel good", "feels.bored": "they're bored", "they.brave": "they're brave", "they.nervy": "they're easily scared", "they.loner": "they like to be alone", "they.fond": "they're fond of you", "they.fear.you": "they're afraid of you",
 "has.friend": "they have a friend out there", "has.rival": "there's somebody they can't stand", "has.feared": "somebody scares them", "has.gone": "somebody they knew is dead", "other.near": "somebody else is right here", "other.liked": "they like that person", "other.disliked": "they don't like that person", "other.kin": "they live or travel with that person", "other.killed": "that person has killed", "other.stole": "that person has stolen", "other.helped": "that person helped them", "you.know.other": "you know that person",
}
r("const F={", "const F={" + ",".join(json.dumps(k) + ":" + json.dumps(v) for k, v in F.items()) + ",")
r('const EX={name:"Mara Hale"', 'const EX={job:"Carpenter",hometown:"Irvington",lost:"Terry",days:"six days",friend:"Lee Marsh",rival:"Cass Dobbins",feared:"Vic Rourke",gone:"Pat Lowell",other:"Sam Tully",housemate:"Robin Pike",name:"Mara Hale"')
r('r.append(el("h2",0,"You: "+t.ask));', 'r.append(el("h2",0,t.ask?"You: "+t.ask:"They bring it up"));if(t.raise)r.append(el("div","when","Only when "+cond(t.raise)));')
r('$("who").textContent=me.known?me.name:"Stranger"', '$("who").textContent=me.name')
i = s.index("function somebody(){"); j = s.index("const holds=")
s = s[:i] + '''function somebody(){
 const f={},on=(k,p=1)=>{f[k]=roll(p)},one=l=>{f[pick(l)]=true};
 f.together=roll(.6);f.housemate=!f.together||roll(.3);
 f["they.trust"]=roll(.8);if(!f["they.trust"])f["they.wary"]=roll(.4);
 one(["they.hungry","they.thirsty","they.tired","they.hurt","they.ok","they.ok","they.ok"]);
 one(["doing.water","doing.food","doing.supplies","doing.nothing","doing.nothing"]);
 one(["morning","evening","night","day","day"]);one(["raining","foggy","cold","hot","fair","fair","fair"]);
 one(["was.builder","was.care","was.law","was.army","was.fire","was.land","was.kitchen","was.thief","was.nothing","was.other"]);
 one(["lost.partner","lost.parent","lost.sibling","lost.friend","lost.nobody"]);one(["got.woods","got.hid","got.people","got.alone","got.fought"]);one(["secret.left","secret.killed","secret.stole","secret.lied"]);
 if(f["they.trust"]){on("they.open",.8);f["they.close"]=f["they.open"]&&roll(.6);on("they.fond",.7)}else on("they.fear.you",.3);
 on("they.honest",.7);on("they.armed",.7);on("you.armed",.5);on("dead.near",.1);on("indoors",.5);on("power.out",.9);one(["they.brave","they.nervy","x"]);on("they.loner",.25);
 if(f.together){one(["together.new","together.long","x"]);one(["for.love","for.love","for.fear","x"]);on("with.others",.3);on("leads.you",.15);on("waiting",.1)}
 if(f.housemate){f["they.home"]=true;f["they.here.home"]=f.indoors;one(["home.new","home.long","x"]);one(["live.love","live.love","live.fear","x"]);on("home.many",.35);on("home.yours",.5);one(["home.foodlow","home.foodfull","x"]);on("home.waterlow",.2);on("home.unsafe",.2);on("they.brought",.25)}
 on("just.fought",.15);on("just.fled",.1);on("you.fled",.07);on("shaken",f["just.fought"]?.7:.1);f["shaken.badly"]=f.shaken&&roll(.4);on("killed.today",.3);on("killed.person",.1);on("saw.death",.1);
 on("has.gone",.35);if(f["has.gone"])one(["grief.fresh","grief.old"]);one(["feels.low","feels.good","feels.bored","x"]);
 on("you.saved.them",.2);on("they.saved.you",.12);on("you.hurt.them",.07);on("has.friend",.6);on("has.rival",.4);on("has.feared",.2);on("they.ill",.06);on("they.bitten",.04);
 on("other.near",.35);if(f["other.near"]){one(["other.liked","other.disliked","x"]);on("other.kin",.3);one(["other.killed","other.stole","other.helped","x","x"]);on("you.know.other",.7)}
 f["name.known"]=true;f["met.often"]=true;f["met.others"]=true;
 return{f,name:pick(["Mara Hale","Dane Bullard","Ruth Ames","Eli Porter","June Castle"]),known:true,said:{},from:0,last:{},
  slot:{...EX,weapon:pick(["Baseball Bat","Crowbar","Hand Axe"]),many:pick(["two or three","half a dozen"]),way:pick(WAYS),homeway:pick(WAYS)}};
}
''' + s[j:]
r("const all=T.filter(t=>!me.said[t.id]&&", "const all=T.filter(t=>t.ask&&!me.said[t.id]&&")
r('!(t.id=="meeting.name"&&me.known)', "true")
r('if(t.id=="meeting.name")me.known=true;', "")
a = re.search(r'const show=\[.*?\]\.filter', s).group(0)
r(a, 'const show=["together","housemate","they.trust","they.wary","for.fear","live.fear","together.new","together.long","home.new","home.long","leads.you","just.fought","just.fled","you.fled","shaken","killed.today","killed.person","saw.death","grief.fresh","grief.old","feels.low","feels.good","feels.bored","they.hungry","they.thirsty","they.tired","they.hurt","they.ill","they.bitten","you.saved.them","they.saved.you","you.hurt.them","home.foodlow","home.unsafe","other.near","dead.near","morning","evening","night","raining","foggy","cold","hot"].filter')
r('speak(me.f["first.meeting"]?"open":"again");root();', '''const up=T.filter(t=>t.raise&&holds(t.raise));
 if(up.length&&roll(.5)){const t=pick(up);me.said[t.id]=1;step(t,t.start)}else{speak("again");root()}''')
# a pick may lead on into another talk: "family.thread/step"
r("function step(t,n){", 'function step(t,n){if(n.includes("/")){const[a,b]=n.split("/");t=T.find(x=>x.id==a);n=b||t.start;me.said[a]=1}')
r("   r.append(d);\n  }\n", """   r.append(d);
  }
  for(const n of names)for(const p of t.steps[n].picks||[])if(p.to.includes("/")){const o=T.find(x=>x.id==p.to.split("/")[0]),y=el("p","you","You: "+p.say+" ");y.append(el("span",0,"(leads on to: "+(o.ask||"another talk")+")"));r.append(y)}
""")
open(sys.argv[1], "w", encoding="utf-8", newline="\n").write(s)
