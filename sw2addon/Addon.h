// PairingScreen.swift's side of Addon.m (as dm/ios/Sources/DmGameMenu.h)
#include <stdbool.h>
#include <stdint.h>
bool dm_sw2_pair(void);
int dm_sw2_status(void);
const char *dm_sw2_pad_name(int i);
int dm_sw2_pad_kind(int i);      // 0 Pro Controller 2, 1 Joy-Con 2 pair, 2 left, 3 right, -1 none
int dm_sw2_pad_player(int i);    // from 0
uint32_t dm_sw2_pad_buttons(int i);
float dm_sw2_pad_axis(int i, int k);   // left x y, right x y
void dm_sw2_hold(bool on);
void dm_sw2_share(bool on);      // a Joy-Con 2 pair: on, one player each; off, one player with both
