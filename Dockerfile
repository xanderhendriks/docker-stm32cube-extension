ARG ENABLE_TOOLCHAIN=false
ARG IMAGE=ubuntu:24.04

# Use base image as extractor for the zip file
FROM ${IMAGE} AS base

RUN <<EOF
  apt-get -y update
  apt-get -y install zip
EOF

# Copy STM32 MCU finder, unzip the installer and delete the zip file
COPY st-mcu-finderlin-v6-1-0.zip /tmp/st-mcu-finder-installer.zip
COPY auto-install-mcu-finder.xml /tmp/st-mcu-finder-installer/
RUN unzip /tmp/st-mcu-finder-installer.zip -d /tmp/st-mcu-finder-installer/ && rm /tmp/st-mcu-finder-installer.zip

# Copy STM32 Cube MX, unzip the installer and delete the zip file
COPY stm32cubemx-lin-v6-16-0.zip /tmp/stm32cubemx-installer.zip
COPY auto-install-cubemx.xml /tmp/stm32cubemx-installer/
RUN unzip /tmp/stm32cubemx-installer.zip -d /tmp/stm32cubemx-installer/ && rm /tmp/stm32cubemx-installer.zip

# Set environment variables and labels in the last tag
FROM ${IMAGE}

ARG UID=1000
ARG GID=1000

ENV STM32CUBECLT_VERSION=1.19.0
ENV DEBIAN_FRONTEND=noninteractive
ENV LICENSE_ALREADY_ACCEPTED=1
ENV TZ=Etc/UTC

# Add the STM32 Cube extension's cmake to PATH
ENV STM32_BUNDLES=/opt/stm32/share/stm32cube/bundles
ENV PATH="${PATH}:${STM32_BUNDLES}/cmake/4.0.1+st.3/bin:${STM32_BUNDLES}/ninja/1.13.1+st.1/bin:${STM32_BUNDLES}/gnu-tools-for-stm32/13.3.1+st.9/bin"

LABEL org.opencontainers.image.authors="Xander Hendriks <xander.hendriks@nx-solutions.com>"

# Install dependencies
RUN <<EOF
  apt-get -y update
  apt-get install -y \
    clang-format \
    clang-tidy \
    cppcheck \
    git \
    libxext6 \
    libxrender1 \
    libxrandr2 \
    libxi6 \
    libxtst6 \
    libfreetype6 \
    libfontconfig1 \
    python-is-python3 \
    python3-pip \
    samba-common-bin \
    sudo \
    usbutils \
    udev
  rm -rf /var/lib/apt/lists/*
EOF

COPY --from=base /tmp/st-mcu-finder-installer /tmp/st-mcu-finder-installer
COPY --from=base /tmp/stm32cubemx-installer /tmp/stm32cubemx-installer

# Install STM32 Cube CLT and delete installer
RUN <<EOF
  $(find /tmp/st-mcu-finder-installer/ -name "SetupSTMCUFinder*") auto-install-mcu-finder.xml
  # rm -r /tmp/st-mcu-finder-installer
EOF

# Install STM32 Cube MX and delete installer
RUN <<EOF
  $(find /tmp/stm32cubemx-installer/ -name "SetupSTM32CubeMX*") auto-install-cubemx.xml
  rm -r /tmp/stm32cubemx-installer
EOF

# Install python dependencies
RUN <<EOF
  pip install --break-system-packages \
  pyserial
EOF

# Create user account.
RUN <<EOF
  # Remove 'ubuntu' user to free UID 1000
  userdel -r ubuntu || true

  # Create user group and user account
  groupadd -g $GID -o user
  useradd -ms /bin/bash --gid $GID --groups plugdev,sudo --uid $UID user

  # Add user account to sudoers
  echo user ' ALL = NOPASSWD: ALL' > /etc/sudoers.d/user
  chmod 0440 /etc/sudoers.d/user
EOF

# Set up STM32 tools in user's home directory
COPY .local /opt/stm32
RUN <<EOF
  ln -s /opt/stm32 /root/.local  
  ln -s /opt/stm32 /home/user/.local
  chown -R user:user /opt/stm32
EOF

# Set up entrypoint and default shell
ENTRYPOINT ["/bin/bash", "-c"]
SHELL ["/bin/bash", "-c"]
CMD ["bin/bash"]