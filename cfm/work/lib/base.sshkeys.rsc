# ============================================================
# cfm lib/base.sshkeys.rsc – feature module of the role base (DG4.6); base only loads it with $cfmFeat if there is a
# file authorized_keys.<user> for a user from users (the manifest only delivers it then).
# Personal admin SSH keys per user (TODO 19, DS3.3): work/authorized_keys.<user> in OpenSSH format, one line per key
# "<type> <base64> [comment]" (ssh-ed25519, ssh-rsa, sk-ssh-ed25519@openssh.com; no OpenSSH options such as command=...
# in front; "#" lines and empty lines do not count). If the file exists for a user from global.rsc users, it is the
# complete target state of that user: base creates missing keys and removes all other keys of this user (including those
# added by hand). Revoking = delete the line + $cfmRelease; revoking all keys of a person = empty the file (only
# comments) - a deleted file, however, leaves the keys: without a file the keys of a user stay untouched. Comparison by
# fingerprint: every key is created (add key=, returns fingerprint) and removed again right away if the user already has
# it - so there is never a moment without a key. If a key fails, base removes nothing for this user (half a target state
# locks nobody out). No add is possible in the dry run - there the comparison is approximate, by the comment (info). The
# password (secret push) stays set but with a key only counts for Winbox/WebFig: RouterOS rejects SSH by password as
# soon as the user has a key (always-allow-password-login=no, TODO 29). Not a replacement for the ssh-keys of the role
# manager (cfm/cfmd-<name>) - those are machine identities, this is about humans.
# ============================================================
:global cfmG; :global cfmDl; :global cfmDry; :global cfmStat
:global cfmLog; :global cfmWarn; :global cfmShowAll; :global cfmShowObj
# The role manager loads the module a second time for the user of the certificate signer (DS3.6): cfmCtx->"users"
:global cfmCtx; :global cfmFGet
:local ul ($cfmG->"users")
:if ([:typeof ($cfmCtx->"users")] = "array") do={ :set ul ($cfmCtx->"users") }
:foreach u,grp in=$ul do={
  :local akf ($cfmDl . "/authorized_keys." . $u)
  # by name instead of /file/find (DG4.1, hundreds of files on the manager); /file/get may still return a deleted file
  # as an entry without a name
  :local akx false
  :onerror e in={ :set akx ([:len [$cfmFGet $akf p="name"]] > 0) } do={}
  :if ($akx and [:len [/user/find where name=$u]] > 0) do={
    :local lines ({})
    :local t ([$cfmFGet $akf must=yes] . "\n")
    :while ([:len $t] > 0) do={
      :local p [:find $t "\n"]
      :local l [:pick $t 0 $p]
      :set t [:pick $t ($p + 1) [:len $t]]
      :if ([:len $l] > 0 and [:pick $l ([:len $l] - 1) [:len $l]] = "\r") do={ :set l [:pick $l 0 ([:len $l] - 1)] }
      :if ([:len $l] > 0 and [:pick $l 0 1] != "#") do={ :set ($lines->[:len $lines]) $l }
    }
    :if ($cfmShowAll = true) do={ $cfmShowObj m="/user/ssh-keys" k=("ak:" . $u) p=({"user"=$u;"keys"=[:len $lines]}) }
    :if ($cfmDry = true) do={
      # Comment = everything after the second field; RouterOS stores it as info
      :local want ({})
      :foreach ln in=$lines do={
        :local c ""
        :local p1 [:find $ln " "]
        :if ([:typeof $p1] = "num") do={
          :local r [:pick $ln ($p1 + 1) [:len $ln]]
          :local p2 [:find $r " "]
          :if ([:typeof $p2] = "num") do={ :set c [:pick $r ($p2 + 1) [:len $r]] }
        }
        :set ($want->("i" . $c)) 1
      }
      :local have ({})
      :local nr 0
      :foreach id in=[/user/ssh-keys/find where user=$u] do={
        :local c ("i" . [:tostr [/user/ssh-keys/get $id info]])
        :set ($have->$c) 1
        :if ([:typeof ($want->$c)] = "nothing") do={ :set nr ($nr + 1) }
      }
      :local na 0
      :foreach c,x in=$want do={ :if ([:typeof ($have->$c)] = "nothing") do={ :set na ($na + 1) } }
      :if (($na + $nr) > 0) do={ $cfmLog ({%XSK001 u=$u na=$na nr=$nr%}) }
    } else={
      # existing keys by fingerprint; remove duplicates right away
      :local have ({})
      :foreach id in=[/user/ssh-keys/find where user=$u] do={
        :local fp ("f" . [:tostr [/user/ssh-keys/get $id fingerprint]])
        :if ([:typeof ($have->$fp)] = "nothing") do={ :set ($have->$fp) $id } else={
          /user/ssh-keys/remove $id
          :set ($cfmStat->"rem") (($cfmStat->"rem") + 1)
          $cfmLog ({%XSK004 u=$u%})
        }
      }
      :local keep ({})
      :local fail 0
      :local i 0
      :foreach ln in=$lines do={
        :set i ($i + 1)
        :onerror e in={
          :local nid [/user/ssh-keys/add user=$u key=$ln]
          :local fp ("f" . [:tostr [/user/ssh-keys/get $nid fingerprint]])
          :if ([:typeof ($have->$fp)] != "nothing" or [:typeof ($keep->$fp)] != "nothing") do={
            /user/ssh-keys/remove $nid
          } else={
            :set ($cfmStat->"add") (($cfmStat->"add") + 1)
            $cfmLog ({%APL061 m="/user/ssh-keys" k=($u . " " . [:tostr [/user/ssh-keys/get $nid info]])%})
          }
          :set ($keep->$fp) 1
        } do={
          :set fail ($fail + 1)
          $cfmWarn ({%XSK002 u=$u i=$i e=$e%})
        }
      }
      :if ($fail > 0) do={
        $cfmWarn ({%XSK003 u=$u fail=$fail%})
      } else={
        :foreach fp,id in=$have do={
          :if ([:typeof ($keep->$fp)] = "nothing") do={
            :local inf [:tostr [/user/ssh-keys/get $id info]]
            /user/ssh-keys/remove $id
            :set ($cfmStat->"rem") (($cfmStat->"rem") + 1)
            $cfmLog ({%APL064 m="/user/ssh-keys" k=($u . " " . $inf)%})
          }
        }
      }
    }
  }
}
