## Summary

<!-- Briefly describe what this PR changes and why. -->

## Related Issue

<!-- Link any related issue, e.g. Closes #123 -->

## Verification Checklist

- [ ] POSIX `/bin/sh` syntax checked (`sh -n`) on all modified shell scripts (BusyBox `ash` compatible — no Bashisms)
- [ ] `ucode -c` syntax checked on `rpcd/ucode/wgopilot` (if modified)
- [ ] `node --check` syntax checked on all modified `web/js/*.js` files
- [ ] Any modified CLI help sheets (`helpers/help/*.txt`) strictly stay within `<= 42` display columns per line
- [ ] Verified on both `fw4` (`nftables`) and `fw3` (`iptables`) paths (if firewall/routing was touched)
- [ ] No personal data, secrets, keys, or tokens included
- [ ] Documentation updated (`README.md`, `docs/*.md`, `web/js/docs.js`, `helpers/help/*.txt`) if user-facing behavior changed
