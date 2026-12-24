# The reading page for round 2, made from round 3's:
#   lua5.1 tools/talk.lua page round2 > out/round2.json ; python tools/reading-page/make2.py out/index.html
import sys, json, re, os, subprocess
here = os.path.dirname(os.path.abspath(__file__))
subprocess.check_call([sys.executable, os.path.join(here, "make3.py"), sys.argv[1]])
s = open(sys.argv[1], encoding="utf-8").read()
def r(a, b):
    global s
    assert s.count(a) == 1, (s.count(a), a[:80])
    s = s.replace(a, b)
d = json.load(open(os.path.join(os.path.dirname(sys.argv[1]), "round2.json"), encoding="utf-8"))
r("147 conversations with the people you travel and live with,", "%d conversations about help, swaps, threats, news and what stands between you," % len(d["threads"]))
s = s.replace("Survivor talk, round 3", "Survivor talk, round 2").replace("round3.json", "round2.json").replace("hnMarks3", "hnMarks2").replace("hnFam3", "hnFam2")
r("Talk to somebody you travel or live with.", "Ask, swap, threaten, tell.")
r(re.search(r"const FAMS=\{.*?\};", s).group(0), 'const FAMS={help:"Help",deals:"Deals",hard:"Hard talk",telling:"Telling",youthem:"You and them"};')
s = s.replace('fam="together"', 'fam="help"')
F = {
 "gives.food": "they'd give you food", "none.food": "they have no food", "short.food": "they have too little food", "gives.water": "they'd give you water", "none.water": "they have no water", "short.water": "they have too little water", "gives.care": "they'd give you a bandage", "none.care": "they have nothing for wounds", "short.care": "they have too little for wounds",
 "they.wounded": "they're bleeding", "they.lets": "they'd let you treat them", "they.tends": "they'd treat you", "they.nokit": "they have no bandage", "they.noblood": "they can't stand blood", "in.reach": "you're close enough", "tending.you": "they're treating you",
 "promise.open": "you promised them something", "promise.due": "your promise is due today", "promise.late": "your promise is overdue", "promise.kept": "you kept your last promise", "promise.broken": "you broke a promise", "they.promised": "they promised you something", "they.owe": "they owe you", "you.owe": "you owe them",
 "you.have.food": "you carry food", "you.have.water": "you carry water", "you.have.care": "you carry bandages or pills", "you.have.weapon": "you carry a spare weapon", "they.have.food": "they carry food", "they.have.water": "they carry water", "they.have.care": "they carry bandages or pills", "they.have.rounds": "they carry rounds",
 "they.asked.help": "they asked you for something", "helped.before": "you helped them before", "refused.before": "you turned them down before", "they.needit": "they really need it",
 "deal.open": "a swap lies between you", "deal.first": "it's your first swap", "deal.fair": "what you offer is about right", "deal.short": "you offer too little", "deal.rich": "you offer more than it's worth", "deal.good.before": "your last swap went well", "deal.bad.before": "your last swap went sour",
 "you.stole": "you stole from them", "you.stole.seen": "they saw you steal it", "they.stole": "they stole from you", "lie.caught": "they caught you in a lie", "you.struck": "you hit them once", "they.struck": "they hit you once", "you.threatened": "you threatened them before", "they.warned": "they've warned you off already",
 "you.robbing": "you're robbing them", "they.robbing": "they're robbing you", "they.stronger": "they'd win a fight", "you.stronger": "you'd win a fight", "gun.on.them": "your gun is on them", "gun.on.you": "their gun is on you", "they.sorry": "they feel bad about it", "you.sorry.before": "you've said sorry before", "made.up": "you made it up",
 "you.know.dead": "you know where the dead are", "you.know.water": "you know of water", "you.know.food": "you know of food", "you.know.bed": "you know of a bed", "they.knew": "they knew already", "news.true": "what you told them last time was true", "news.false": "what you told them last time was false",
 "told.alone": "you told them you're alone", "told.family": "you told them of your family", "told.job": "you told them your job", "treated.them": "you bound their wound", "treated.you": "they bound yours", "gift.them": "you gave them something", "gift.you": "they gave you something", "you.ignored": "you walked off while they were talking",
}
r("const F={", "const F={" + ",".join(json.dumps(k) + ":" + json.dumps(v) for k, v in F.items()) + ",")
r('const EX={', 'const EX={theirs:"Canned Corn",yours:"Bandage",owed:"Antibiotics",gift:"Wool Hat",stolen:"Canned Soup",deadway:"south",place:"west",')
i = s.index("function somebody(){"); j = s.index("const holds=")
s = s[:i] + '''function somebody(){
 const f={},on=(k,p=1)=>{f[k]=roll(p)},one=l=>{f[pick(l)]=true};
 f["first.meeting"]=roll(.3);const old=!f["first.meeting"];
 f["they.trust"]=old&&roll(.4);if(!f["they.trust"])f["they.wary"]=roll(.6);
 one(["they.hungry","they.thirsty","they.tired","they.hurt","they.ok","they.ok"]);if(f["they.hurt"])on("they.wounded",.7);
 one(["doing.water","doing.food","doing.supplies","doing.home","doing.nothing","doing.nothing"]);
 one(["morning","evening","night","day","day"]);one(["raining","foggy","cold","hot","fair","fair","fair"]);
 one(["was.builder","was.care","was.law","was.army","was.fire","was.land","was.kitchen","was.thief","was.nothing","was.other"]);
 one(["lost.partner","lost.parent","lost.sibling","lost.friend","lost.nobody"]);
 for(const k of["food","water","care"]){one(["gives."+k,"none."+k,"short."+k,"x"]);on("they.have."+k,f["none."+k]?0:.7);on("you.have."+k,.5)}
 on("you.have.weapon",.4);on("they.have.rounds",.2);on("they.needit",.4);on("they.honest",.65);on("they.armed",.7);on("you.armed",.6);on("they.home",.5);f["they.here.home"]=f["they.home"]&&roll(.25);on("you.in.home",f["they.here.home"]?.5:0);
 on("you.hurt",.2);on("you.bleeding",f["you.hurt"]?.7:0);on("you.hungry",.3);on("you.thirsty",.3);on("they.lets",.6);on("they.tends",.5);on("they.nokit",.2);on("in.reach");
 one(["they.brave","they.nervy","x"]);on("they.loner",.3);one(["they.stronger","you.stronger","x"]);on("dead.near",.1);on("just.fled",.08);on("just.fought",.08);on("indoors",.4);on("power.out",.9);on("met.others",.5);on("they.alone",.7);
 if(old){
  if(f["they.trust"]){on("they.fond",.5);on("they.open",.5);f["they.close"]=f["they.open"]&&roll(.4)}else{on("they.fear.you",.25);on("they.grudge",.3)}
  one(["promise.open","promise.due","promise.late","x","x","x"]);if(f["promise.due"]||f["promise.late"])f["promise.open"]=true;one(["promise.kept","promise.broken","x","x"]);on("they.promised",.15);on("they.owe",.25);on("you.owe",.2);
  on("they.asked.help",.2);on("helped.before",.3);on("refused.before",.15);one(["deal.good.before","deal.bad.before","deal.first"]);
  one(["you.stole","they.stole","lie.caught","you.struck","they.struck","you.threatened","x","x","x","x","x"]);if(f["you.stole"])on("you.stole.seen",.5);on("they.warned",.1);on("they.sorry",f["they.stole"]||f["they.struck"]?.5:0);on("you.sorry.before",.1);on("made.up",.1);
  one(["news.true","news.false","x","x"]);one(["told.alone","told.family","told.job","x"]);on("treated.them",.2);on("treated.you",.15);on("gift.them",.25);on("gift.you",.15);on("you.ignored",.1);on("away.long",.15);on("you.saved.them",.15);on("they.saved.you",.1);on("you.fled",.06);on("you.hurt.them",.06);on("met.often",.5);
 }else f["deal.first"]=true;
 on("deal.open",.3);if(f["deal.open"])one(["deal.fair","deal.short","deal.rich"]);
 one(["you.robbing","they.robbing","x","x","x","x","x","x","x"]);one(["gun.on.them","gun.on.you","x","x","x","x","x","x","x"]);
 for(const k of["dead","water","food","bed"])on("you.know."+k,.45);on("they.knew",.25);
 on("has.friend",.5);on("has.rival",.3);on("has.gone",.3);on("other.near",.2);if(f["other.near"]){one(["other.liked","other.disliked","x"]);one(["other.killed","other.stole","other.helped","x"]);on("you.know.other",.6)}
 one(["feels.low","feels.good","feels.bored","x","x"]);on("shaken",.12);on("they.ill",.08);on("they.bitten",.04);
 const known=f["they.trust"]||old&&roll(.5);f["name.known"]=known;
 return{f,name:pick(["Mara Hale","Dane Bullard","Ruth Ames","Eli Porter","June Castle"]),known,said:{},from:0,last:{},
  slot:{...EX,weapon:pick(["Baseball Bat","Crowbar","Hand Axe"]),many:pick(["two or three","half a dozen"]),way:pick(WAYS),homeway:pick(WAYS),deadway:pick(WAYS),place:pick(WAYS)}};
}
''' + s[j:]
r('$("who").textContent=me.name', '$("who").textContent=me.known?me.name:"Stranger"')
a = re.search(r'const show=\[.*?\]\.filter', s).group(0)
r(a, 'const show=["first.meeting","they.trust","they.wary","they.fear.you","they.grudge","they.hungry","they.thirsty","they.tired","they.hurt","they.ill","they.bitten","you.bleeding","you.robbing","they.robbing","gun.on.them","gun.on.you","they.stronger","you.stronger","deal.open","deal.short","deal.fair","deal.rich","deal.bad.before","promise.due","promise.late","promise.open","promise.broken","promise.kept","you.stole","they.stole","lie.caught","you.struck","they.struck","you.threatened","news.true","news.false","away.long","you.saved.them","they.saved.you","gift.them","gift.you","they.owe","you.owe","you.in.home","other.near","dead.near","night","raining","cold","hot"].filter')
r('speak("again");root()', 'speak(me.f["first.meeting"]?"open":"again");root()')
open(sys.argv[1], "w", encoding="utf-8", newline="\n").write(s)
