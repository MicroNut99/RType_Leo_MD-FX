/* main.c - R-Type Leo MD-FX / Gun Force II's 68000 side (m92x/src-md; Chilly Willy's, MIT, as Mega Man X CD32X's).
 * Everything is in crt0.s: do_main puts the core's window in, gives its board byte, DIP switches and key, looks for
 * MD+, lets the SH2s run and serves the master's music commands from the 68000's RAM. */
extern void do_main(void);

int main(void)
{
    do_main();                                                      /* never returns */
    return 0;
}
