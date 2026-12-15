#ifndef _BOSS_KEY_H_
#  define _BOSS_KEY_H_

#include "general.h"

#ifdef __cplusplus
extern "C" {
#endif

extern unsigned __stdcall bosskey_thread(void * lparam);
extern void WINAPI uninstall_bosskey(void);

#ifdef __cplusplus
}
#endif

#endif /* end _BOSS_KEY_H_ */
