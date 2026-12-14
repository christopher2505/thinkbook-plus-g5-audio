obj-m += thinkbook_hybrid_wmi.o

KDIR ?= /lib/modules/$(shell uname -r)/build

ifeq ($(shell grep -q '^CONFIG_CC_IS_CLANG=y' $(KDIR)/include/config/auto.conf 2>/dev/null && echo 1),1)
LLVM ?= 1
KBUILD_FLAGS := LLVM=$(LLVM)
else
KBUILD_FLAGS :=
endif

all:
	$(MAKE) -C $(KDIR) M=$(CURDIR) $(KBUILD_FLAGS) modules

clean:
	$(MAKE) -C $(KDIR) M=$(CURDIR) $(KBUILD_FLAGS) clean
