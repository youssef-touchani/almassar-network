# ALMASSAR: a company network on one Linux machine

A company with three departments, a router and a server, built with Linux network namespaces. Each department gets its address by DHCP and can use internal DNS, HTTPS and FTPS, and the Internet through NAT.

ALMASSAR is the fictional company of a network administration project at UIR (third year, April 2026). In December 2026 I ran my old scripts again on a clean system, found that they did not work, and corrected them.

```mermaid
flowchart TD
    P[purchases<br/>172.17.1.0/24] --- B
    C[clients<br/>172.17.4.0/24] --- B
    H[hr<br/>172.17.6.0/24] --- B
    S[services 172.17.0.2<br/>DNS, HTTPS, FTPS] --- B
    B[backbone<br/>routing, firewall, DHCP] --- M[Linux host<br/>NAT] --- I[Internet]
```

## Run it

Use a test virtual machine with Ubuntu 24.04. The scripts need root and create network interfaces, firewall rules and three `ftp_` users. Do not use a machine that also runs Docker, because both use `172.17.0.0/16`.

```bash
sudo apt install nginx vsftpd isc-dhcp-server isc-dhcp-client bind9 bind9-dnsutils iptables curl python3
sudo systemctl disable --now nginx vsftpd named isc-dhcp-server
sudo bash scripts/up.sh
sudo bash scripts/04_test.sh
sudo bash scripts/99_teardown.sh
```

Every push also builds the network and runs the 39 tests on a GitHub machine: see the Actions tab. Saved result: [39 passed, 0 failed](results/corrected_scripts.txt).

## 37 tests passed and nothing worked

In April, the project worked on my Kali machine ([DHCP lease](screenshots/2026-04-dhcp.png), [ping between departments](screenshots/2026-04-ping.png)). The screenshots show server settings that are not in the scripts I saved, so some steps were done by hand and never written down.

Running only the saved scripts gives [37 tests passed and 5 failed](results/original_scripts.txt). But from inside a department, DNS, HTTPS and DHCP did not answer at all. The tests passed because they asked the wrong question:

| Old test | Why it passed anyway |
|---|---|
| DNS resolves a name | It asked the host itself, not a department |
| HTTPS page loads | Same: it used `127.0.0.1` on the host |
| DHCP server is running | A process was running, but no department could get an address |
| DHCP has three subnets | It only searched for text in the configuration file |

The new tests act like a user: they run inside each department and check the result. For example, a refused login must fail with "login denied". Otherwise a stopped server would pass the test.

## What I corrected

| Problem in the saved scripts | Correction |
|---|---|
| DNS, HTTPS and FTPS ran on the host instead of in `services` | Each server now starts inside its namespace |
| No link between the backbone and the host, so no Internet | Added the missing link and routes |
| FTPS did not start, because vsftpd does not accept a comment after a value | Comments moved to their own lines |
| Any department could reach everything in the others | The backbone blocks this by default. Only ping is allowed between departments |
| Departments had fixed addresses | They get one by DHCP |
| Same password for the three FTP users, written in the scripts | Random passwords, created at each start |
| Tests ignored certificate errors | A small internal authority signs the certificates and clients check them |
| Cleaning up deleted all NAT rules of the machine | It removes only the rules of this lab |

The course password was replaced by `COURSE_PASSWORD` in `original/`.

## Limits

- Everything runs on one kernel. Namespaces separate networks, not whole machines.
- The firewall allows all outgoing Internet traffic.
- The HTTPS page is one line of text. The subject is the network, not the website.
- IPv4 only. ISC DHCP is no longer developed, and a new network should use Kea.
- The DNS server does not check DNSSEC signatures.

## Files

`scripts/` creates, tests and removes the network. `config/` has the server settings. `original/` has my scripts from April 2026.

Built with the help of AI tools.
