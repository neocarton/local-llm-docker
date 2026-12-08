@echo off

call local-llm-env.bat

cd llama-cpp\
call start_512k.bat
call log.bat
