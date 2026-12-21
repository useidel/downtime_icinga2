# downtime_icinga2
Shell script to set/remove a downtime to/from a server (and services) for Icinga2

Still early days ... but seems to do the job for basic stuff

The script is intended to be the target of (soft) links which either set or remove downtime(s). Downtimes are set if the name of the (soft) link contains ".on." (e.g. "downtime.on.sh"), any other name removes them. Personally I use these file names "downtime.on.sh" and "downtime.off.sh".

```
ln -s downtime.icinga2.sh downtime.on.sh
ln -s downtime.icinga2.sh downtime.off.sh
```

## Requirements

* bash (4.2 or newer)
* curl
* host (only needed if the server is not known to Icinga2 under the given name and a DNS alias lookup is tried)

## Configuration

The defaults (Icinga2 host, API port, credentials, CA certificate, comment, author) can be set at the top of the script or, better, in the file `~/.downtime.icinga2.conf`, which is read if it exists. Keep that file readable only by yourself (`chmod 600`), e.g.:

```
MYICINGAHOST=youricinga2host.example.com
MYICINGAPORT=5665
MYICINGAADMIN=icinga2adminuser
MYICINGAPWD=icinga2adminpassword
MYCACERT=/var/lib/icinga2/certs/ca.crt
MYCOMMENT="Known problem or simple restart"
MYAUTHOR="Icinga2-Boss"
```

Options given on the command line (e.g. `-m` for the comment) override these settings. The password is handed over to curl via stdin, so it does not show up in the process list.

If `MYCACERT` is empty the certificate of the Icinga2 instance is NOT checked. Setting it to the CA certificate of your Icinga2 instance is recommended.

## Behaviour

* Options can be given in any order.
* Without `-c` the downtime covers the server and its own services only. With `-c` the child hosts of the server, as defined by Icinga2 dependencies, additionally get a downtime which is triggered by the downtime of the server (`DowntimeTriggeredChildren`). Services of the child hosts are not covered.
* Before doing anything the script checks that the Icinga2 API is reachable and the credentials are valid, and that the server is a known host object in Icinga2. If it is not, a local DNS lookup is tried (e.g. for aliases or FQDNs) and the resulting short name is checked again.
* The exit code is 0 on success and 1 on any error (wrong usage, API not reachable, unknown server, or an API call failing). When removing downtimes, a "not found" answer (HTTP 404) of Icinga2 for the services of the server (e.g. a server without services) is not treated as an error.

![screenshot](assets/images/downtime_icinga2_usage.png)

```
$ downtime.on.sh 

 This will set/remove a server including all child services in/from Icinga2 maintenance.


 Usage: downtime.on.sh -s <server> <-h icingahost> <-u adminname> <-p password> <-d downtimelength> <-c> <-m comment>

   -s: the server you want to add a downtime
   -h: where the icinga2 instance is running
   -u: the name of the icinga2 admin user
   -p: the password of the icinga2 admin user
   -d: in seconds starting from now (default is 7200)
   -c: also cover child hosts of the server (as defined by Icinga2 dependencies)
   -m: comment of the downtime (default is "Known problem or simple restart")

$
$
$
$ downtime.off.sh 

 This will set/remove a server including all child services in/from Icinga2 maintenance.


 Usage: downtime.off.sh -s <server> <-h icingahost> <-u adminname> <-p password>

   -s: the server you want to remove a downtime
   -h: where the icinga2 instance is running
   -u: the name of the icinga2 admin user
   -p: the password of the icinga2 admin user

$

```
