import re

p = 'index.html'
s = open(p, encoding='utf-8').read()

# 1) fix sheet-foot indentation in auth modal
s = s.replace('''      <div class="save-hint" id="authHint">클럽 비밀번호를 잊으면 관리자에게 알려 주세요.</div>
</div>
  </div>
</div>''', '''      <div class="save-hint" id="authHint">클럽 비밀번호를 잊으면 관리자에게 알려 주세요.</div>
    </div>
  </div>
</div>''')

start = s.find('  function fillClubOptions() {')
end = s.find('  function signOut() {')
assert start > 0 and end > start, "auth block not found"

new_js = open('scripts/new_auth.js', encoding='utf-8').read()
s = s[:start] + new_js + s[end:]

# 2) authPanel state
s = s.replace('  var authMode = "signin";', '  var authMode = "signin";\n  var authPanel = "club";')

# 3) wiring block
old_wire = '''    var t1 = document.getElementById("authTabSignin");
    var t2 = document.getElementById("authTabSignup");
    if (t1) t1.addEventListener("click", function () { authMode = "signin"; syncAuthTabs(); });
    if (t2) t2.addEventListener("click", function () { authMode = "signup"; syncAuthTabs(); });
    var submit = document.getElementById("authSubmit");
    if (submit) submit.addEventListener("click", submitAuth);
    ["authEmail", "authPassword", "authName", "authClub"].forEach(function (id) {
      var n = document.getElementById(id);
      if (n) n.addEventListener("keydown", function (e) { if (e.key === "Enter") { e.preventDefault(); submitAuth(); } });
    });'''
new_wire = '''    var tc = document.getElementById("authTabClub");
    var ta = document.getElementById("authTabAdmin");
    if (tc) tc.addEventListener("click", function () { authPanel = "club"; syncAuthUI(); });
    if (ta) ta.addEventListener("click", function () { authPanel = "admin"; syncAuthUI(); });
    var m1 = document.getElementById("authModeSignin");
    var m2 = document.getElementById("authModeSignup");
    if (m1) m1.addEventListener("click", function () { authMode = "signin"; syncAuthUI(); });
    if (m2) m2.addEventListener("click", function () { authMode = "signup"; syncAuthUI(); });
    var cs = document.getElementById("authClubSubmit");
    if (cs) cs.addEventListener("click", submitClubAuth);
    var as = document.getElementById("authAdminSubmit");
    if (as) as.addEventListener("click", submitAdminAuth);
    ["authPassword", "authName"].forEach(function (id) {
      var n = document.getElementById(id);
      if (n) n.addEventListener("keydown", function (e) { if (e.key === "Enter") { e.preventDefault(); submitClubAuth(); } });
    });
    ["authEmail", "authPassword2"].forEach(function (id) {
      var n = document.getElementById(id);
      if (n) n.addEventListener("keydown", function (e) { if (e.key === "Enter") { e.preventDefault(); submitAdminAuth(); } });
    });'''
assert old_wire in s, "wire block not found"
s = s.replace(old_wire, new_wire)

# 4) CSS
s = s.replace('  .auth-submit{width:100%;margin-top:14px}',
              '  .auth-submit{width:100%;margin-top:14px}\n'
              '  .auth-tabs-2{margin-top:2px;margin-bottom:2px}\n'
              '  .auth-note{font-size:11px;color:var(--text-muted);line-height:1.6;margin-top:10px}')

open(p, 'w', encoding='utf-8').write(s)
print("js replaced ok")

html = open(p, encoding='utf-8').read()
import esprima
for i, sc in enumerate(re.findall(r'<script>(.*?)</script>', html, re.S)):
    try:
        esprima.parseScript(sc)
        print(i, "OK")
    except Exception as e:
        print(i, "FAIL", e)
