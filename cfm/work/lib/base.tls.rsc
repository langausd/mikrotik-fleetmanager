# ============================================================
# cfm lib/base.tls.rsc – feature module of the role base (DG4.6): certificates of a public CA (DS3.6, TODO 25)
# The agent loads it in every run (not only with the apply) if the manifest contains "tls":
#   :set st [$cfmTls tls=($mf->"tls") st=$st key=<device key> mgr=<manager>]
# tls = {"cn"=<name>.<domain>;"f"=<path on the manager>;"h"=<SHA-512 of the certificate provided>;"r"=<days>;"s"=<services>;
#        "a"=<further names, e.g. dns.<domain> of the DNS self-service (TODO 69, DN3.2.1)>}
#  A certificate without all names from a counts as missing (new CSR). If the new one carries the name of the
#  self-service and the old one does not, the run forgets the manifest hash and schedules a follow-up run in 30 s: that
#  one applies and opens www-ssl instead of www for the zones.
#  1. If a new certificate is available (h), load it, check the hash, import the chain and then the key (tls.key). Only
#     if the import results in a certificate for cn WITH a private key does it go to the services and get the name
#     cfm-tls; the chain is called cfm-tls-ca-<skid>. Otherwise the import is discarded and the old one stays active.
#  2. If there is no valid certificate for cn or it is valid for less than r days: create a new key and CSR (passphrase
#     = device key). The CSR is in <cfmTmp>/out/tls.csr, the manager fetches it with the status; the encrypted key stays
#     on the device in <cfm>/tls.key until the import.
# Status for the manager: st->"tls" = {"cn";"d"=days left (-1 = none);"st"=ok|csr|err;"e"=error}, st->"csr" = MD5 of the
# CSR.
# ============================================================
:global cfmTls do={
  :global cfmFetch; :global cfmWrite; :global cfmDir; :global cfmFGet; :global cfmTmp
  :local d $cfmDir
  # CSR next to the status (<cfmTmp>/out, fetched by the manager); key and certificate stay in the storage (TODO 129)
  :local o ($cfmTmp . "/out")
  :local s $st
  :local cn [:tostr ($tls->"cn")]
  # further names (a): SAN text for the CSR and a marker whether the CSR already matches
  :local san ("DNS:" . $cn)
  :local alt ""
  :foreach x in=($tls->"a") do={ :set san ($san . ",DNS:" . [:tostr $x]); :set alt ($alt . "," . [:tostr $x]) }
  # does a certificate (get array) have all names from a?
  :local hasAlt do={ :local sa [:convert [:tostr ($1->"subject-alt-name")] transform=lc]; :local r true; :foreach x in=$2 do={ :if ([:typeof [:find $sa ("dns:" . [:convert [:tostr $x] transform=lc])]] != "num") do={ :set r false } }; :return $r }
  # did the previous certificate already carry the further names? (independent of the site data, which only the apply
  # loads)
  :local altBefore false
  :onerror e in={ :local c0 [/certificate/find where name="cfm-tls"]; :if ([:len $c0] > 0) do={ :set altBefore [$hasAlt [/certificate/get ($c0->0)] ($tls->"a")] } } do={}
  :local rn [:tonum ($tls->"r")]
  :if ([:typeof $rn] != "num" or $rn < 1) do={ :set rn 30 }
  :local err ""
  # new key needed (the existing one does not match or is missing)
  :local renew false
  # Passphrase for the key: the device key (only known here), shortened
  :local pw [:pick $key 0 32]
  :local fex do={ :global cfmFGet; :local r false; :onerror e in={ :set r ([:len [$cfmFGet $1 p="name"]] > 0) } do={}; :return $r }

  # --- 1. take over an available certificate ---
  :local h [:tostr ($tls->"h")]
  :if ([:len $h] > 0 and $h != [:tostr ($s->"tlsh")]) do={
    :set ($s->"tlsh") $h
    :if (![$fex ($d . "/tls.key")]) do={
      :set err {%XTL001%}
      :set renew true
    } else={
      :local cf ($d . "/tls.crt")
      :local got ""
      :if ([$cfmFetch r=($tls->"f") l=$cf prefer=$mgr] != "") do={
        :delay 300ms
        :onerror e in={ :set got [$cfmFGet $cf must=yes] } do={}
      }
      :if ([:convert $got transform=sha512 to=hex] != $h) do={
        :set err {%XTL002%}
        :set ($s->"tlsh")
        :onerror e in={ /file/remove $cf } do={}
      } else={
        :local before ({})
        :foreach i in=[/certificate/find] do={ :set ($before->[:tostr $i]) 1 }
        :onerror e in={
          /certificate/import file-name=$cf passphrase=""
          /certificate/import file-name=($d . "/tls.key") passphrase=$pw
        } do={ :set err ({%XTL003 e=$e%}) }
        :local leaf ""
        :local news ({})
        :foreach i in=[/certificate/find] do={
          :if ([:typeof ($before->[:tostr $i])] = "nothing") do={
            :set ($news->[:len $news]) $i
            :local g [/certificate/get $i]
            :if ([:tostr ($g->"common-name")] = $cn and ($g->"private-key") = true) do={ :set leaf $i }
          }
        }
        :if ([:len [:tostr $leaf]] = 0) do={
          :if ([:len $err] = 0) do={ :set err {%XTL004%} }
          :set renew true
          :foreach i in=$news do={ :onerror e in={ /certificate/remove $i } do={} }
        } else={
          # to the services, then remove the old one and rename (the service refers to the ID)
          :foreach sv in=($tls->"s") do={
            :onerror e in={ /ip/service/set [find where name=$sv and !dynamic] certificate=$leaf } do={}
          }
          /certificate/remove [find where name="cfm-tls"]
          /certificate/set $leaf name="cfm-tls" trusted=no
          :local la [:tostr [/certificate/get $leaf akid]]
          :foreach i in=$news do={
            :if ($i != $leaf) do={
              :local sk [:tostr [/certificate/get $i skid]]
              :local nm ("cfm-tls-ca-" . [:pick $sk 0 8])
              :if ([:len [/certificate/find where name=$nm]] > 0) do={ /certificate/remove $i } else={ /certificate/set $i name=$nm trusted=no }
            }
          }
          # Chain of earlier certificates: only keep what the new one (or its intermediate certificate) needs
          :local keep ({})
          :foreach i in=[/certificate/find where name~"^cfm-tls-ca-"] do={
            :if ([:tostr [/certificate/get $i skid]] = $la) do={
              :set ($keep->[:tostr $i]) 1
              :local a2 [:tostr [/certificate/get $i akid]]
              :foreach j in=[/certificate/find where name~"^cfm-tls-ca-"] do={ :if ([:tostr [/certificate/get $j skid]] = $a2) do={ :set ($keep->[:tostr $j]) 1 } }
            }
          }
          :foreach i in=[/certificate/find where name~"^cfm-tls-ca-"] do={ :if ([:typeof ($keep->[:tostr $i])] = "nothing") do={ /certificate/remove $i } }
          :log info ({%XTL005 cn=$cn after=[:tostr [/certificate/get $leaf invalid-after]]%})
          # Name of the DNS self-service new in the certificate: a follow-up run applies (www-ssl for the zones)
          :if ([:len $alt] > 0 and !$altBefore and [$hasAlt [/certificate/get $leaf] ($tls->"a")]) do={ :set ($s->"mfh"); :log info ({%XTL009 cn=[:pick $alt 1 [:len $alt]]%})
            # Follow-up run in 30 s instead of only after the agent interval (like a skipped run, otherwise www for up
            # to 15 min)
            :if ([:len [/system/scheduler/find where name="cfm-agent-retry"]] = 0) do={ /system/scheduler/add name=cfm-agent-retry interval=30s comment="cfm-sys:retry" on-event="/system/scheduler/remove [find where name=cfm-agent-retry]; /system script run cfm-agent" }
          }
          :onerror e in={ /file/remove ($o . "/tls.csr") } do={}
          :set ($s->"csr")
        }
        :onerror e in={ /file/remove $cf } do={}
        :onerror e in={ /file/remove ($d . "/tls.key") } do={}
      }
    }
  }

  # --- 2. state of the current certificate ---
  :local left -1
  :local cur [/certificate/find where name="cfm-tls"]
  :if ([:len $cur] > 0) do={
    :local g [/certificate/get ($cur->0)]
    :if ([:tostr ($g->"common-name")] = $cn and ($g->"private-key") = true and [$hasAlt $g ($tls->"a")]) do={
      :set left 0
      :onerror e in={ :set left ([:tonsec ($g->"expires-after")] / 86400000000000) } do={}
      :if ($left < 0) do={ :set left 0 }
    }
  }

  # --- 3. CSR if needed ---
  :if ($left < $rn) do={
    :local have ([$fex ($o . "/tls.csr")] and [$fex ($d . "/tls.key")] and [:tostr ($s->"tlscn")] = ($cn . $alt) and !$renew)
    :if (!$have) do={
      :onerror e in={
        /certificate/remove [find where name="cfm-tls-req"]
        :foreach f in={"certificate-request.pem";"certificate-request_key.pem"} do={ :onerror e2 in={ /file/remove $f } do={} }
        /certificate/add name="cfm-tls-req" common-name=$cn subject-alt-name=$san key-size=2048 key-usage=digital-signature,key-encipherment,tls-server days-valid=90
        /certificate/create-certificate-request template="cfm-tls-req" key-passphrase=$pw
        :local w 0
        :while ($w < 20 and !([$fex "certificate-request.pem"] and [$fex "certificate-request_key.pem"])) do={ :delay 500ms; :set w ($w + 1) }
        :delay 500ms
        :local csr [/file/get "certificate-request.pem" contents]
        :local kc [/file/get "certificate-request_key.pem" contents]
        :if ([:len $csr] < 100 or [:len $kc] < 100) do={ :error {%XTL006%} }
        $cfmWrite ($d . "/tls.key") $kc
        $cfmWrite ($o . "/tls.csr") $csr
        :set ($s->"csr") [:convert $csr transform=md5 to=hex]
        :set ($s->"tlscn") ($cn . $alt)
        :log info ({%XTL007 cn=$cn%})
      } do={ :set err ("CSR: " . $e) }
      /certificate/remove [find where name="cfm-tls-req"]
      :foreach f in={"certificate-request.pem";"certificate-request_key.pem"} do={ :onerror e2 in={ /file/remove $f } do={} }
    }
  } else={
    :if ([:len [:tostr ($s->"csr")]] > 0) do={
      :onerror e in={ /file/remove ($o . "/tls.csr") } do={}
      :set ($s->"csr")
    }
  }
  :local stt "ok"
  :if ($left < $rn) do={ :set stt "csr" }
  :if ([:len $err] > 0) do={ :set stt "err"; :global cfmAsc; :log warning ({%XTL008 cn=$cn err=[$cfmAsc $err]%}) }
  :set ($s->"tls") ({"cn"=$cn;"d"=$left;"st"=$stt;"e"=$err})
  :return $s
}
