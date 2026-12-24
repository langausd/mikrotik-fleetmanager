# ============================================================
# cfm lib/base.tls.rsc – Feature-Modul der Rolle base (DG4.6): Zertifikate einer öffentlichen CA (DS3.6, TODO 25)
# Lädt der Agent bei jedem Lauf (nicht nur beim Apply), wenn das Manifest "tls" enthält:
#   :set st [$cfmTls tls=($mf->"tls") st=$st key=<Geräteschlüssel> mgr=<Manager>]
# tls = {"cn"=<name>.<domain>;"f"=<Pfad am Manager>;"h"=<SHA-512 des bereitliegenden Zertifikats>;"r"=<Tage>;"s"=<Dienste>;
#        "a"=<weitere Namen, z.B. dns.<domain> der DNS-Selbstbedienung (TODO 69, DN3.2.1)>}
#  Ein Zertifikat ohne alle Namen aus a gilt als fehlend (neuer CSR). Trägt das neue den Namen der Selbstbedienung und
#  das alte nicht, vergisst der Lauf den Manifest-Hash und plant einen Folgelauf in 30 s: Der wendet an und gibt den
#  Zonen www-ssl statt www.
#  1. Liegt ein neues Zertifikat bereit (h), laden, Hash prüfen, Kette und dann den Schlüssel (tls.key) importieren.
#     Nur wenn der Import ein Zertifikat für cn MIT privatem Schlüssel ergibt, geht es an die Dienste und heißt
#     cfm-tls; die Kette heißt cfm-tls-ca-<skid>. Sonst wird der Import verworfen, das alte bleibt aktiv.
#  2. Fehlt ein gültiges Zertifikat für cn oder gilt es weniger als r Tage: neuen Schlüssel und CSR erzeugen
#     (Passphrase = Geräteschlüssel). Der CSR liegt in <cfmTmp>/out/tls.csr, der Manager holt ihn mit dem Status;
#     der verschlüsselte Schlüssel bleibt bis zum Import in <cfm>/tls.key auf dem Gerät.
# Status für den Manager: st->"tls" = {"cn";"d"=Resttage (-1 = keins);"st"=ok|csr|err;"e"=Fehler}, st->"csr" = MD5 des CSR.
# ============================================================
:global cfmTls do={
  :global cfmFetch; :global cfmWrite; :global cfmDir; :global cfmFGet; :global cfmTmp
  :local d $cfmDir
  # CSR neben dem Status (<cfmTmp>/out, holt der Manager); Schlüssel und Zertifikat bleiben in der Ablage (TODO 129)
  :local o ($cfmTmp . "/out")
  :local s $st
  :local cn [:tostr ($tls->"cn")]
  # weitere Namen (a): SAN-Text für den CSR und Merker, ob der CSR schon dazu passt
  :local san ("DNS:" . $cn)
  :local alt ""
  :foreach x in=($tls->"a") do={ :set san ($san . ",DNS:" . [:tostr $x]); :set alt ($alt . "," . [:tostr $x]) }
  # hat ein Zertifikat (get-Array) alle Namen aus a?
  :local hasAlt do={ :local sa [:convert [:tostr ($1->"subject-alt-name")] transform=lc]; :local r true; :foreach x in=$2 do={ :if ([:typeof [:find $sa ("dns:" . [:convert [:tostr $x] transform=lc])]] != "num") do={ :set r false } }; :return $r }
  # trug das bisherige Zertifikat die weiteren Namen schon? (unabhängig von den Site-Daten, die nur der Apply lädt)
  :local altBefore false
  :onerror e in={ :local c0 [/certificate/find where name="cfm-tls"]; :if ([:len $c0] > 0) do={ :set altBefore [$hasAlt [/certificate/get ($c0->0)] ($tls->"a")] } } do={}
  :local rn [:tonum ($tls->"r")]
  :if ([:typeof $rn] != "num" or $rn < 1) do={ :set rn 30 }
  :local err ""
  # neuer Schlüssel nötig (der vorhandene passt nicht oder fehlt)
  :local renew false
  # Passphrase für den Schlüssel: der Geräteschlüssel (nur hier bekannt), gekürzt
  :local pw [:pick $key 0 32]
  :local fex do={ :global cfmFGet; :local r false; :onerror e in={ :set r ([:len [$cfmFGet $1 p="name"]] > 0) } do={}; :return $r }

  # --- 1. bereitliegendes Zertifikat übernehmen ---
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
          # an die Dienste, dann das alte weg und umbenennen (der Dienst verweist auf die ID)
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
          # Kette früherer Zertifikate: nur behalten, was das neue (oder dessen Zwischenzertifikat) braucht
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
          # Name der DNS-Selbstbedienung neu im Zertifikat: Folgelauf wendet an (www-ssl für die Zonen)
          :if ([:len $alt] > 0 and !$altBefore and [$hasAlt [/certificate/get $leaf] ($tls->"a")]) do={ :set ($s->"mfh"); :log info ({%XTL009 cn=[:pick $alt 1 [:len $alt]]%})
            # Folgelauf in 30 s statt erst nach dem Agent-Intervall (wie ein übersprungener Lauf, sonst bis 15 min www)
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

  # --- 2. Zustand des aktuellen Zertifikats ---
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

  # --- 3. CSR, wenn nötig ---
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
