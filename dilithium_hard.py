from ftdi_interface import *
import random
import math
import serial
import time


class DILITHIUMhard:

    def __init__(self):
        self.ADDR_CONT = 0x0002
        self.ADDR_ENRECV = 0x0008
        self.ADDR_MODE = 0x000C
        self.ADDR_LNUM = 0x000E
        self.ADDR_INMESSAGE = 0x0100            # 输入消息的首地址
        self.ADDR_INRAN = 0x0150                # 输入随机数的首地址

        self.ADDR_OUTSIG = 0x0190                 # 输出签名的起始地址


        # self.ftdi = SaseboGii()

        try:
            # 设置读取超时时间为1s
            self.data_com = serial.Serial("COM4", 19200, timeout=1, write_timeout=0)
        except IOError:
            raise IOError("UART Port Open Error")


    # rst
    def _open(self):
        rst = '01000200040100020000'
        rst_send = bytes.fromhex(rst)
        self.data_com.write(rst_send)
        # self.ftdi.write(self.ADDR_CONT, 0x0004)
        # self.ftdi.write(self.ADDR_CONT, 0x0000)

    def _close(self):
        self.data_com.close()

    # 向sasebo输入数据，随机数，密钥等

    # 设置消息
    def _setMessage(self, dat: bytes):
        # 从0x0100开始到0x013e，每个地址间隔2，共32个地址
        start_addr = self.ADDR_INMESSAGE 
        
        # 生成32个偶数地址的完整列表
        addr_list = [start_addr + i*2 for i in range(32)]
        
        # 为每个地址添加0x01前缀，格式化为6位十六进制字符串
        m_addr = [f'01{addr:04X}' for addr in addr_list]
        
        # 为每个地址准备数据，确保数据长度足够
        m_send = [bytes.fromhex(m_addr[n]) + dat[2*n : 2*n + 2] for n in range(32)]         # 地址+数据
        self.data_com.write(b''.join(m_send))         # 将字节数组连接成一个字节串


    # 设置随机数种子
    def _setRan(self, dat: bytes):
        start_addr = self.ADDR_INRAN 
        
        # 生成16个偶数地址的完整列表
        addr_list = [start_addr + i*2 for i in range(16)]
        
        # 为每个地址添加0x01前缀，格式化为6位十六进制字符串
        ran_addr = [f'01{addr:04X}' for addr in addr_list]
        
        # 为每个地址准备数据，确保数据长度足够
        ran_send = [bytes.fromhex(ran_addr[n]) + dat[2*n : 2*n + 2] for n in range(16)]         # 地址+数据
        self.data_com.write(b''.join(ran_send))         # 将字节数组连接成一个字节串
        

    # 读取设备输出消息
    # def _readR(self, length:int):
    #     return self.ftdi.readBurst(self.ADDR_OUTR, length)
    #
    # def _readS(self, length:int):
    #     return self.ftdi.readBurst(self.ADDR_OUTS, length)

    def _readSig(self, length: int):
                # 从0x0100开始到0x013e，每个地址间隔2，共32个地址
        start_addr = self.ADDR_OUTSIG 
        
        # 生成32个偶数地址的完整列表
        addr_list = [start_addr + i*2 for i in range(16)]
        
        # 为每个地址添加0x00前缀，格式化为6位十六进制字符串
        outsig_addr = [f'00{addr:04X}' for addr in addr_list]
        
        # 为每个地址准备数据，确保数据长度足够
        outsig_send = [bytes.fromhex(outsig_addr[n]) for n in range(16)]
        self.data_com.write(b''.join(outsig_send))
        return  self.data_com.read(32)                  # 读取16个地址对应的32个字节

        # return self.ftdi.readBurst(self.ADDR_OUTQX, length)


    # 控制位传输, 开始执行
    def _blkdrdy(self):
        self.data_com.write(bytes.fromhex('0100020008'))


    def _iffinished(self):
        self.data_com.write(bytes.fromhex('000002'))
        finish_num = self.data_com.read(2)
        if int.from_bytes(finish_num, 'big') == 0:      # 执行完毕且结果有效
            return 1
        else:
            if int.from_bytes(finish_num, 'big') == 3:     # 标量乘完毕但结果无效
                return 2
            else:                   # 标量乘未完成
                return 0
            
    

    def Sign(self, message: bytes, ran_num:bytes):
        self._open()
        flag = -1
        out_sig = bytearray(32)         # 读取输出结果
        if message is None or ran_num is None:
            print('it has error')
            self._close()
            return flag, "no sig"
        # 设置运算数
        self._setMessage(message)
        self._setRan(ran_num)

        self._blkdrdy()

        c = 0
        finish_return = 0
        while finish_return == 0:
            finish_return = self._iffinished()
            c += 1
        if finish_return == 1:
            out_sig = self._readSig(32)
            flag = 0
        elif finish_return == 2:
            print("finished, but result is invalid")
            flag = -1

        self._close()
        return flag, out_sig
    

if __name__ == '__main__':
    dilithium = DILITHIUMhard()
    dilithium._open()
    message = int('0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF', 16).to_bytes(64, byteorder='little')
    # ran_num = os.urandom(16)
    ran_num = int('A1B2C3D4E5F60718293A4B5C6D7E8F90A1B2C3D4E5F60718293A4B5C6D7E8F90', 16).to_bytes(32, byteorder='little')
    flag, sig = dilithium.Sign(message, ran_num)
    print(flag)
    print(sig.hex())
    dilithium._close()


