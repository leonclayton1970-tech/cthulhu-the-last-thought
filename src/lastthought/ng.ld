/* Neo Geo P ROM: vectors and header from 0, work RAM is addressed by equates */
OUTPUT_FORMAT("elf32-m68k")
ENTRY(User)
SECTIONS
{
  . = 0;
  .text : { KEEP(*(.text.header)) *(.text*) . = ALIGN(2); *(.rodata*) *(.data*) . = ALIGN(2); }
  /DISCARD/ : { *(.bss*) *(.comment) }
}
