#!KAMAILIO

debug=2
log_stderror=yes
children=4
enable_tls=yes

listen=udp:172.20.0.10:5060
listen=tcp:172.20.0.10:5060
listen=tls:172.20.0.10:5061

loadmodule "pv.so"
loadmodule "xlog.so"
loadmodule "tm.so"
loadmodule "sl.so"
loadmodule "rr.so"
loadmodule "maxfwd.so"
loadmodule "textops.so"
loadmodule "siputils.so"
loadmodule "tls.so"

modparam("tls", "config", "/etc/kamailio/tls.cfg")

request_route {
    if (!mf_process_maxfwd_header("10")) {
        sl_send_reply("483", "Too Many Hops");
        exit;
    }

    xlog("L_INFO", "$rm from $si:$sp via $pr, R-URI: $ru\n");

    if (is_method("OPTIONS") && $rU == $null) {
        sl_send_reply("200", "OK");
        exit;
    }

    if (is_method("CANCEL")) {
        if (t_check_trans()) {
            route(RELAY);
        }
        exit;
    }

    if (has_totag()) {
        if (loose_route()) {
            route(RELAY);
            exit;
        }
        xlog("L_INFO", "in-dialog $rm bez Route, posílám na trunk\n");
    }

    if (is_method("INVITE")) {
        record_route();
    }

    $du = "sip:172.20.0.20:${TRUNK_PORT};transport=${TRUNK_PROTO}";
    route(RELAY);
}

route[RELAY] {
    if (!t_relay()) {
        sl_reply_error();
    }
    exit;
}
