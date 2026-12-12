// 控制管道的写端由菜单栏进程持有。管道关闭时结束提频会话。
#include <spawn.h>
#include <sys/wait.h>
#include <unistd.h>
#include <signal.h>
#include <poll.h>
#include <time.h>
#include <errno.h>
#include <stdlib.h>
#include <stdio.h>
int main(int argc, char **argv) {
    if (argc!=2 || geteuid()==0) return 64;
    pid_t child;
    char *args[]={argv[1],"--once","on",NULL};
    char *env[]={"PATH=/usr/bin:/bin",NULL};
    if(posix_spawn(&child,argv[1],NULL,NULL,args,env)) return 69;
    struct pollfd p={STDIN_FILENO,POLLIN|POLLHUP,0};
    struct timespec start,t;
    clock_gettime(CLOCK_MONOTONIC,&start);
    for(;;){
        int status=0;
        pid_t r=waitpid(child,&status,WNOHANG);
        if(r==child) return WIFEXITED(status)?WEXITSTATUS(status):1;
        if(r<0 && errno!=EINTR) return 70;
        clock_gettime(CLOCK_MONOTONIC,&t);
        if(t.tv_sec-start.tv_sec>=1800)break;
        int rc=poll(&p,1,300);
        if(rc>0 || (rc<0 && errno!=EINTR))break;
    }
    kill(child,SIGTERM);
    while(waitpid(child,NULL,0)<0 && errno==EINTR){}
    return 0;
}
